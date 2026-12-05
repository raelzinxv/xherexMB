#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <dispatch/dispatch.h>
#import "FloatingButton.h"

// ============================================================
// Offsets do dump.cs (RVA no UnityFramework)
// PlayerController::Kick()         RVA: 0x3465930
// GamePadLayout::GetKickState      RVA: 0x32CF4A0
// GamePadLayout::instance          static field offset: 0x20
// PlayerController::ALL            static field offset: 0x0
// PlayerController::IsMe           RVA: 0x3454DC0
// ============================================================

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
typedef void* (*il2cpp_object_new_t)(void* klass);
typedef void* (*il2cpp_string_new_t)(const char* str);

static void* g_PlayerControllerClass = NULL;
static void* g_GamePadLayoutClass = NULL;
static void* g_KickMethod = NULL;
static void* g_IsMeMethod = NULL;
static void* g_GetKickStateMethod = NULL;
static void* g_GamePadLayoutInstanceField = NULL;
static void* g_PlayerControllerAllField = NULL;
static void* g_CurrentKickStateField = NULL;
static il2cpp_runtime_invoke_t g_il2cpp_runtime_invoke = NULL;
static il2cpp_field_static_get_value_t g_il2cpp_field_static_get = NULL;
static il2cpp_field_static_set_value_t g_il2cpp_field_static_set = NULL;
static il2cpp_field_get_value_t g_il2cpp_field_get = NULL;
static il2cpp_field_set_value_t g_il2cpp_field_set = NULL;
static uintptr_t g_UnityFrameworkBase = 0;
static dispatch_once_t g_ResolveOnce = 0;

static void ResolveIL2CPPExportsCallback(void* context);

// ============================================================
// Resolve tudo via IL2CPP metadata - VERSÃO ROBUSTA
// ============================================================
static void ResolveIL2CPPExports() {
    if (g_UnityFrameworkBase) return;
    
    // 1. Acha UnityFramework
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
    
    if (!handle) {
        NSLog(@"[MamoballDylib] ERRO: UnityFramework não encontrado");
        return;
    }
    
    g_UnityFrameworkBase = (uintptr_t)handle;
    NSLog(@"[MamoballDylib] UnityFramework base: 0x%lx", g_UnityFrameworkBase);
    
    // 2. Resolve IL2CPP exports do libil2cpp (ou do próprio UnityFramework)
    void* il2cpp_handle = dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD);
    if (!il2cpp_handle) il2cpp_handle = handle;
    
    if (!il2cpp_handle) {
        NSLog(@"[MamoballDylib] ERRO: libil2cpp não encontrado");
        return;
    }
    
    // Carrega todos os function pointers
    il2cpp_class_from_name_t class_from_name = (il2cpp_class_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_from_name");
    il2cpp_class_get_method_from_name_t class_get_method = (il2cpp_class_get_method_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_method_from_name");
    il2cpp_class_get_field_from_name_t class_get_field = (il2cpp_class_get_field_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_field_from_name");
    g_il2cpp_field_static_get = (il2cpp_field_static_get_value_t)dlsym(il2cpp_handle, "il2cpp_field_static_get_value");
    g_il2cpp_field_static_set = (il2cpp_field_static_set_value_t)dlsym(il2cpp_handle, "il2cpp_field_static_set_value");
    g_il2cpp_field_get = (il2cpp_field_get_value_t)dlsym(il2cpp_handle, "il2cpp_field_get_value");
    g_il2cpp_field_set = (il2cpp_field_set_value_t)dlsym(il2cpp_handle, "il2cpp_field_set_value");
    il2cpp_domain_get_t domain_get = (il2cpp_domain_get_t)dlsym(il2cpp_handle, "il2cpp_domain_get");
    il2cpp_domain_get_assemblies_t domain_get_assemblies = (il2cpp_domain_get_assemblies_t)dlsym(il2cpp_handle, "il2cpp_domain_get_assemblies");
    il2cpp_assembly_get_image_t assembly_get_image = (il2cpp_assembly_get_image_t)dlsym(il2cpp_handle, "il2cpp_assembly_get_image");
    g_il2cpp_runtime_invoke = (il2cpp_runtime_invoke_t)dlsym(il2cpp_handle, "il2cpp_runtime_invoke");
    
    NSLog(@"[MamoballDylib] IL2CPP exports: class_from_name=%p, class_get_method=%p, class_get_field=%p", class_from_name, class_get_method, class_get_field);
    NSLog(@"[MamoballDylib] IL2CPP exports: field_static_get=%p, field_static_set=%p, field_get=%p, field_set=%p", g_il2cpp_field_static_get, g_il2cpp_field_static_set, g_il2cpp_field_get, g_il2cpp_field_set);
    NSLog(@"[MamoballDylib] IL2CPP exports: domain_get=%p, domain_get_assemblies=%p, assembly_get_image=%p, runtime_invoke=%p", domain_get, domain_get_assemblies, assembly_get_image, g_il2cpp_runtime_invoke);
    
    if (!class_from_name || !class_get_method || !class_get_field || !g_il2cpp_field_static_get || !g_il2cpp_field_static_set || !g_il2cpp_field_get || !g_il2cpp_field_set || !domain_get || !domain_get_assemblies || !assembly_get_image || !g_il2cpp_runtime_invoke) {
        NSLog(@"[MamoballDylib] ERRO: Alguns exports IL2CPP faltando");
        return;
    }
    
    // 3. Percorre assemblies
    void* domain = domain_get();
    size_t asm_count = 0;
    void* assemblies_ptr = domain_get_assemblies(domain, &asm_count);
    void** assemblies = (void**)assemblies_ptr;
    
    NSLog(@"[MamoballDylib] Encontrados %zu assemblies", asm_count);
    
    for (size_t i = 0; i < asm_count; i++) {
        void* image = assembly_get_image(assemblies[i]);
        if (!image) continue;
        
        // Procura PlayerController
        if (!g_PlayerControllerClass) {
            g_PlayerControllerClass = class_from_name(image, "", "PlayerController");
            if (g_PlayerControllerClass) {
                NSLog(@"[MamoballDylib] ✓ Achou PlayerController no assembly %zu", i);
                g_KickMethod = class_get_method(g_PlayerControllerClass, "Kick", 0);
                g_IsMeMethod = class_get_method(g_PlayerControllerClass, "IsMe", 0);
                g_PlayerControllerAllField = class_get_field(g_PlayerControllerClass, "ALL");
                if (g_KickMethod) NSLog(@"[MamoballDylib]   Kick method: %p", g_KickMethod);
                if (g_IsMeMethod) NSLog(@"[MamoballDylib]   IsMe method: %p", g_IsMeMethod);
                if (g_PlayerControllerAllField) NSLog(@"[MamoballDylib]   ALL field: %p", g_PlayerControllerAllField);
            }
        }
        
        // Procura GamePadLayout
        if (!g_GamePadLayoutClass) {
            g_GamePadLayoutClass = class_from_name(image, "", "GamePadLayout");
            if (g_GamePadLayoutClass) {
                NSLog(@"[MamoballDylib] ✓ Achou GamePadLayout no assembly %zu", i);
                g_GetKickStateMethod = class_get_method(g_GamePadLayoutClass, "GetKickState", 0);
                g_GamePadLayoutInstanceField = class_get_field(g_GamePadLayoutClass, "instance");
                g_CurrentKickStateField = class_get_field(g_GamePadLayoutClass, "mCurrentKickState");
                if (g_GetKickStateMethod) NSLog(@"[MamoballDylib]   GetKickState method: %p", g_GetKickStateMethod);
                if (g_GamePadLayoutInstanceField) NSLog(@"[MamoballDylib]   instance field: %p", g_GamePadLayoutInstanceField);
                if (g_CurrentKickStateField) NSLog(@"[MamoballDylib]   mCurrentKickState field: %p", g_CurrentKickStateField);
            }
        }
        
        if (g_PlayerControllerClass && g_GamePadLayoutClass) break;
    }
    
    if (!g_PlayerControllerClass) NSLog(@"[MamoballDylib] ERRO: PlayerController não encontrado");
    if (!g_GamePadLayoutClass) NSLog(@"[MamoballDylib] ERRO: GamePadLayout não encontrado");
}

static void ResolveIL2CPPExportsCallback(void* context) {
    (void)context;
    ResolveIL2CPPExports();
}

// ============================================================
// Chama método instance via il2cpp_runtime_invoke
// ============================================================
static void InvokeInstanceMethod(void* obj, void* method, const char* name) {
    if (!g_il2cpp_runtime_invoke || !obj || !method) {
        NSLog(@"[MamoballDylib] %s: invoke não disponível (obj=%p, method=%p)", name, obj, method);
        return;
    }
    void* exc = NULL;
    void* params[1] = { NULL };
    NSLog(@"[MamoballDylib] Invocando %s no obj=%p...", name, obj);
    void* result = g_il2cpp_runtime_invoke(method, obj, params, &exc);
    if (exc) NSLog(@"[MamoballDylib] %s: EXCEÇÃO %p", name, exc);
    else NSLog(@"[MamoballDylib] %s: OK (result=%p)", name, result);
}

// ============================================================
// Pega instância do PlayerController local (IsMe == true)
// ============================================================
static void* GetLocalPlayerController() {
    if (!g_PlayerControllerClass || !g_PlayerControllerAllField || !g_IsMeMethod || !g_il2cpp_runtime_invoke || !g_il2cpp_field_static_get) {
        NSLog(@"[MamoballDylib] GetLocalPlayerController: dependências faltando");
        return NULL;
    }
    
    // Pega lista ALL (static field)
    void* all_list = NULL;
    g_il2cpp_field_static_get(g_PlayerControllerAllField, &all_list);
    if (!all_list) {
        NSLog(@"[MamoballDylib] PlayerController.ALL é NULL");
        return NULL;
    }
    NSLog(@"[MamoballDylib] PlayerController.ALL: %p", all_list);
    
    // List é um Il2CppList - precisa iterar
    // Método simples: tenta pegar o primeiro elemento via reflection
    // Mas como não temos a API de List, vamos tentar outra abordagem
    
    // Tenta achar via GamePadLayout -> mMyPlayerController
    return NULL;
}

// ============================================================
// Executa o macro: seta kick state no GamePadLayout
// ============================================================
static void ExecuteKickMacro() {
    dispatch_once_f(&g_ResolveOnce, NULL, ResolveIL2CPPExportsCallback);
    
    if (!g_GamePadLayoutInstanceField || !g_CurrentKickStateField || !g_il2cpp_field_static_get || !g_il2cpp_field_set) {
        NSLog(@"[MamoballDylib] Macro: dependências faltando para setar kick state");
        return;
    }
    
    // 1. Pega GamePadLayout.instance
    void* gamepad_instance = NULL;
    g_il2cpp_field_static_get(g_GamePadLayoutInstanceField, &gamepad_instance);
    if (!gamepad_instance) {
        NSLog(@"[MamoballDylib] GamePadLayout.instance é NULL");
        return;
    }
    NSLog(@"[MamoballDylib] GamePadLayout.instance: %p", gamepad_instance);
    
    // 2. Seta mCurrentKickState = KICK (2)
    int32_t kick_value = 2; // KickState.KICK = 2
    g_il2cpp_field_set(gamepad_instance, g_CurrentKickStateField, &kick_value);
    NSLog(@"[MamoballDylib] ✓ Setei mCurrentKickState = KICK (2)");
    
    // 3. Delay
    usleep(16000);
    
    // 4. Seta mCurrentKickState = POWER_KICK (3)
    int32_t powerkick_value = 3; // KickState.POWER_KICK = 3
    g_il2cpp_field_set(gamepad_instance, g_CurrentKickStateField, &powerkick_value);
    NSLog(@"[MamoballDylib] ✓ Setei mCurrentKickState = POWER_KICK (3)");
    
    // 5. Tenta também chamar Kick() direto no local player se achar
    void* local_player = GetLocalPlayerController();
    if (local_player && g_KickMethod) {
        InvokeInstanceMethod(local_player, g_KickMethod, "Kick");
    }
    
    NSLog(@"[MamoballDylib] Macro executado completo");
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
            NSLog(@"[MamoballDylib] Botão flutuante criado");
        } else {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SetupFloatingButton(); });
        }
    });
}

__attribute__((constructor))
static void MamoballDylib_Init() {
    NSLog(@"[MamoballDylib] Dylib carregada, agendando setup...");
    dispatch_async(dispatch_get_main_queue(), ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SetupFloatingButton(); });
    });
}

__attribute__((destructor))
static void MamoballDylib_Cleanup() {
    dispatch_async(dispatch_get_main_queue(), ^{ [[FloatingButton sharedInstance] remove]; });
    NSLog(@"[MamoballDylib] Dylib descarregada");
}
