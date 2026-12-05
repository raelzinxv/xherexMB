#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <dispatch/dispatch.h>
#import <os/log.h>
#import "FloatingButton.h"

static os_log_t g_log = NULL;

#define LOG(fmt, ...) do { \
    if (!g_log) g_log = os_log_create("com.mamoball.dylib", "main"); \
    os_log(g_log, "[MamoballDylib] " fmt, ##__VA_ARGS__); \
} while(0)

// IL2CPP runtime exports
typedef void* (*il2cpp_class_from_name_t)(void* image, const char* namespaze, const char* name);
typedef void* (*il2cpp_class_get_method_from_name_t)(void* klass, const char* name, int argsCount);
typedef void* (*il2cpp_class_get_field_from_name_t)(void* klass, const char* name);
typedef void (*il2cpp_field_static_get_value_t)(void* field, void* output);
typedef void (*il2cpp_field_static_set_value_t)(void* field, void* value);
typedef void (*il2cpp_field_get_value_t)(void* obj, void* field, void* output);
typedef void (*il2cpp_field_set_value_t)(void* obj, void* field, void* value);
typedef void* (*il2cpp_domain_get_t)(void);
typedef void* (*il2cpp_domain_get_assemblies_t)(void* domain, size_t* size);
typedef void* (*il2cpp_assembly_get_image_t)(void* assembly);
typedef void* (*il2cpp_runtime_invoke_t)(void* method, void* obj, void** params, void** exc);

static void* g_GamePadLayoutClass = NULL;
static void* g_GamePadKickButtonsLayoutClass = NULL;
static void* g_InputButtonClass = NULL;
static void* g_GamePadLayoutInstanceField = NULL;
static void* g_KickButtonsLayoutField = NULL;
static void* g_IbKickField = NULL;
static void* g_IbPowerKickField = NULL;
static void* g_OnGamePadElementTouchDownMethod = NULL;
static il2cpp_runtime_invoke_t g_il2cpp_runtime_invoke = NULL;
static il2cpp_field_static_get_value_t g_il2cpp_field_static_get = NULL;
static il2cpp_field_get_value_t g_il2cpp_field_get = NULL;
static il2cpp_field_set_value_t g_il2cpp_field_set = NULL;
static uintptr_t g_UnityFrameworkBase = 0;
static dispatch_once_t g_ResolveOnce = 0;

static void ResolveIL2CPPExportsCallback(void* context);

// ============================================================
// Resolve IL2CPP metadata - foca no input system
// ============================================================
static void ResolveIL2CPPExports() {
    if (g_UnityFrameworkBase) return;
    
    void* handle = dlopen("UnityFramework", RTLD_LAZY | RTLD_NOLOAD);
    if (!handle) {
        const char* paths[] = { "@executable_path/Frameworks/UnityFramework.framework/UnityFramework" };
        for (size_t i = 0; i < sizeof(paths)/sizeof(paths[0]); i++) {
            handle = dlopen(paths[i], RTLD_LAZY);
            if (handle) break;
        }
    }
    if (!handle) {
        uint32_t n = _dyld_image_count();
        for (uint32_t i = 0; i < n; i++) {
            const char* name = _dyld_get_image_name(i);
            if (name && strstr(name, "UnityFramework")) {
                handle = dlopen(name, RTLD_LAZY | RTLD_NOLOAD);
                if (handle) break;
            }
        }
    }
    if (!handle) { LOG("ERRO: UnityFramework não encontrado"); return; }
    g_UnityFrameworkBase = (uintptr_t)handle;
    LOG("UnityFramework base: 0x%lx", g_UnityFrameworkBase);
    
    void* il2cpp_handle = dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD);
    if (!il2cpp_handle) il2cpp_handle = handle;
    if (!il2cpp_handle) { LOG("ERRO: libil2cpp não encontrado"); return; }
    
    il2cpp_class_from_name_t class_from_name = (il2cpp_class_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_from_name");
    il2cpp_class_get_method_from_name_t class_get_method = (il2cpp_class_get_method_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_method_from_name");
    il2cpp_class_get_field_from_name_t class_get_field = (il2cpp_class_get_field_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_field_from_name");
    g_il2cpp_field_static_get = (il2cpp_field_static_get_value_t)dlsym(il2cpp_handle, "il2cpp_field_static_get_value");
    g_il2cpp_field_get = (il2cpp_field_get_value_t)dlsym(il2cpp_handle, "il2cpp_field_get_value");
    g_il2cpp_field_set = (il2cpp_field_set_value_t)dlsym(il2cpp_handle, "il2cpp_field_set_value");
    il2cpp_domain_get_t domain_get = (il2cpp_domain_get_t)dlsym(il2cpp_handle, "il2cpp_domain_get");
    il2cpp_domain_get_assemblies_t domain_get_assemblies = (il2cpp_domain_get_assemblies_t)dlsym(il2cpp_handle, "il2cpp_domain_get_assemblies");
    il2cpp_assembly_get_image_t assembly_get_image = (il2cpp_assembly_get_image_t)dlsym(il2cpp_handle, "il2cpp_assembly_get_image");
    g_il2cpp_runtime_invoke = (il2cpp_runtime_invoke_t)dlsym(il2cpp_handle, "il2cpp_runtime_invoke");
    
    if (!class_from_name || !class_get_method || !class_get_field || !g_il2cpp_field_static_get || !g_il2cpp_field_get || !domain_get || !domain_get_assemblies || !assembly_get_image || !g_il2cpp_runtime_invoke) {
        LOG("ERRO: exports IL2CPP faltando"); return;
    }
    
    void* domain = domain_get();
    size_t asm_count = 0;
    void* assemblies_ptr = domain_get_assemblies(domain, &asm_count);
    void** assemblies = (void**)assemblies_ptr;
    LOG("Encontrados %zu assemblies", asm_count);
    
    for (size_t i = 0; i < asm_count; i++) {
        void* image = assembly_get_image(assemblies[i]);
        if (!image) continue;
        
        // GamePadLayout
        if (!g_GamePadLayoutClass) {
            g_GamePadLayoutClass = class_from_name(image, "", "GamePadLayout");
            if (g_GamePadLayoutClass) {
                LOG("Achou GamePadLayout no assembly %zu", i);
                g_GamePadLayoutInstanceField = class_get_field(g_GamePadLayoutClass, "instance");
                g_KickButtonsLayoutField = class_get_field(g_GamePadLayoutClass, "kickButtonsLayout");
                g_OnGamePadElementTouchDownMethod = class_get_method(g_GamePadLayoutClass, "OnGamePadElementTouchDown", 1);
                if (g_GamePadLayoutInstanceField) LOG("instance field: %p", g_GamePadLayoutInstanceField);
                if (g_KickButtonsLayoutField) LOG("kickButtonsLayout field: %p", g_KickButtonsLayoutField);
                if (g_OnGamePadElementTouchDownMethod) LOG("OnGamePadElementTouchDown: %p", g_OnGamePadElementTouchDownMethod);
            }
        }
        
        // GamePadKickButtonsLayout
        if (!g_GamePadKickButtonsLayoutClass) {
            g_GamePadKickButtonsLayoutClass = class_from_name(image, "", "GamePadKickButtonsLayout");
            if (g_GamePadKickButtonsLayoutClass) {
                LOG("Achou GamePadKickButtonsLayout no assembly %zu", i);
                g_IbKickField = class_get_field(g_GamePadKickButtonsLayoutClass, "ibKick");
                g_IbPowerKickField = class_get_field(g_GamePadKickButtonsLayoutClass, "ibPowerKick");
                if (g_IbKickField) LOG("ibKick field: %p", g_IbKickField);
                if (g_IbPowerKickField) LOG("ibPowerKick field: %p", g_IbPowerKickField);
            }
        }
        
        // InputButton (para verificação de tipo)
        if (!g_InputButtonClass) {
            g_InputButtonClass = class_from_name(image, "", "InputButton");
            if (g_InputButtonClass) {
                LOG("Achou InputButton no assembly %zu", i);
            }
        }
        
        if (g_GamePadLayoutClass && g_GamePadKickButtonsLayoutClass && g_InputButtonClass) break;
    }
}

static void ResolveIL2CPPExportsCallback(void* context) { (void)context; ResolveIL2CPPExports(); }

// ============================================================
// Chama método instance com 1 parâmetro
// ============================================================
static void InvokeMethod1Param(void* obj, void* method, void* param, const char* name) {
    if (!g_il2cpp_runtime_invoke || !obj || !method) return;
    void* exc = NULL;
    void* params[1] = { param };
    LOG("Invocando %s(obj=%p, param=%p)...", name, obj, param);
    void* result = g_il2cpp_runtime_invoke(method, obj, params, &exc);
    if (exc) LOG("%s: EXCEÇÃO %p", name, exc); else LOG("%s: OK", name);
}

// ============================================================
// Executa macro: simula toque no ibKick -> delay -> ibPowerKick
// ============================================================
static void ExecuteKickMacro() {
    dispatch_once_f(&g_ResolveOnce, NULL, ResolveIL2CPPExportsCallback);
    
    // 1. Pega GamePadLayout.instance
    if (!g_GamePadLayoutInstanceField || !g_il2cpp_field_static_get) {
        LOG("GamePadLayout.instance field não disponível");
        return;
    }
    
    void* gamepad = NULL;
    g_il2cpp_field_static_get(g_GamePadLayoutInstanceField, &gamepad);
    if (!gamepad) { LOG("GamePadLayout.instance é NULL"); return; }
    LOG("GamePadLayout.instance: %p", gamepad);
    
    // 2. Pega kickButtonsLayout do GamePadLayout
    if (!g_KickButtonsLayoutField || !g_il2cpp_field_get) {
        LOG("kickButtonsLayout field não disponível");
        return;
    }
    
    void* kick_buttons_layout = NULL;
    g_il2cpp_field_get(gamepad, g_KickButtonsLayoutField, &kick_buttons_layout);
    if (!kick_buttons_layout) { LOG("kickButtonsLayout é NULL"); return; }
    LOG("GamePadKickButtonsLayout: %p", kick_buttons_layout);
    
    // 3. Pega ibKick (InputButton)
    if (!g_IbKickField) { LOG("ibKick field não disponível"); return; }
    
    void* ib_kick = NULL;
    g_il2cpp_field_get(kick_buttons_layout, g_IbKickField, &ib_kick);
    if (!ib_kick) { LOG("ibKick é NULL"); return; }
    LOG("ibKick (InputButton): %p", ib_kick);
    
    // 4. Simula toque no ibKick via OnGamePadElementTouchDown
    if (g_OnGamePadElementTouchDownMethod) {
        InvokeMethod1Param(gamepad, g_OnGamePadElementTouchDownMethod, ib_kick, "OnGamePadElementTouchDown(ibKick)");
    }
    
    usleep(16000);
    
    // 5. Pega ibPowerKick
    if (!g_IbPowerKickField) { LOG("ibPowerKick field não disponível"); return; }
    
    void* ib_power_kick = NULL;
    g_il2cpp_field_get(kick_buttons_layout, g_IbPowerKickField, &ib_power_kick);
    if (!ib_power_kick) { LOG("ibPowerKick é NULL"); return; }
    LOG("ibPowerKick (InputButton): %p", ib_power_kick);
    
    // 6. Simula toque no ibPowerKick
    if (g_OnGamePadElementTouchDownMethod) {
        InvokeMethod1Param(gamepad, g_OnGamePadElementTouchDownMethod, ib_power_kick, "OnGamePadElementTouchDown(ibPowerKick)");
    }
    
    LOG("Macro executado: toque simulado em ibKick -> ibPowerKick");
}

// ============================================================
// Botão flutuante
// ============================================================
static void SetupFloatingButton() {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow* keyWindow = [UIApplication sharedApplication].keyWindow;
        if (!keyWindow) {
            for (UIWindow* window in [UIApplication sharedApplication].windows) {
                if (window.windowLevel == UIWindowLevelNormal && !window.hidden && window.frame.size.width > 0) {
                    keyWindow = window; break;
                }
            }
        }
        if (keyWindow) {
            [[FloatingButton sharedInstance] showInWindow:keyWindow];
            [[FloatingButton sharedInstance] setActionBlock:^{ ExecuteKickMacro(); }];
            LOG("Botão flutuante criado");
        } else {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SetupFloatingButton(); });
        }
    });
}

__attribute__((constructor))
static void MamoballDylib_Init() {
    LOG("Dylib carregada, agendando setup...");
    dispatch_async(dispatch_get_main_queue(), ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SetupFloatingButton(); });
    });
}

__attribute__((destructor))
static void MamoballDylib_Cleanup() {
    dispatch_async(dispatch_get_main_queue(), ^{ [[FloatingButton sharedInstance] remove]; });
    LOG("Dylib descarregada");
}
