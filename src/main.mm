#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <dispatch/dispatch.h>
#import "FloatingButton.h"

// ============================================================
// Offsets do dump.cs (RVA no UnityFramework)
// VibrationUtils::Kick        RVA: 0x322F2B4
// VibrationUtils::PowerKick   RVA: 0x322F3D0
// ============================================================

static const uintptr_t OFFSET_KICK        = 0x322F2B4;
static const uintptr_t OFFSET_POWER_KICK  = 0x322F3D0;

// Tipos de função IL2CPP (diretas, para fallback)
typedef void (*VibrationUtils_Kick_t)(void* methodInfo);
typedef void (*VibrationUtils_PowerKick_t)(void* methodInfo);

// IL2CPP runtime exports
typedef void* (*il2cpp_class_from_name_t)(void* image, const char* namespaze, const char* name);
typedef void* (*il2cpp_class_get_method_from_name_t)(void* klass, const char* name, int argsCount);
typedef void* (*il2cpp_domain_get_t)(void);
typedef void* (*il2cpp_domain_get_assemblies_t)(void* domain, size_t* size);
typedef void* (*il2cpp_assembly_get_image_t)(void* assembly);
// il2cpp_runtime_invoke: void* il2cpp_runtime_invoke(void* method, void* obj, void** params, void** exc)
typedef void* (*il2cpp_runtime_invoke_t)(void* method, void* obj, void** params, void** exc);

static void* g_KickMethodInfo = NULL;
static void* g_PowerKickMethodInfo = NULL;
static il2cpp_runtime_invoke_t g_il2cpp_runtime_invoke = NULL;
static uintptr_t g_UnityFrameworkBase = 0;
static dispatch_once_t g_ResolveOnce = 0;

// Forward declaration
static void ResolveIL2CPPExportsCallback(void* context);

// ============================================================
// Resolve símbolos + MethodInfo + il2cpp_runtime_invoke
// ============================================================
static void ResolveIL2CPPExports() {
    if (g_UnityFrameworkBase) return;
    
    // 1. Acha UnityFramework
    void* handle = dlopen("UnityFramework", RTLD_LAZY | RTLD_NOLOAD);
    
    if (!handle) {
        const char* searchPaths[] = {
            "@executable_path/Frameworks/UnityFramework.framework/UnityFramework",
        };
        for (size_t i = 0; i < sizeof(searchPaths)/sizeof(searchPaths[0]); i++) {
            handle = dlopen(searchPaths[i], RTLD_LAZY);
            if (handle) break;
        }
    }
    
    if (!handle) {
        uint32_t imageCount = _dyld_image_count();
        for (uint32_t i = 0; i < imageCount; i++) {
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
    
    // 2. Resolve IL2CPP exports
    void* il2cpp_handle = dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD);
    if (!il2cpp_handle) {
        il2cpp_handle = handle;
    }
    
    if (il2cpp_handle) {
        il2cpp_class_from_name_t class_from_name = (il2cpp_class_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_from_name");
        il2cpp_class_get_method_from_name_t class_get_method = (il2cpp_class_get_method_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_method_from_name");
        il2cpp_domain_get_t domain_get = (il2cpp_domain_get_t)dlsym(il2cpp_handle, "il2cpp_domain_get");
        il2cpp_domain_get_assemblies_t domain_get_assemblies = (il2cpp_domain_get_assemblies_t)dlsym(il2cpp_handle, "il2cpp_domain_get_assemblies");
        il2cpp_assembly_get_image_t assembly_get_image = (il2cpp_assembly_get_image_t)dlsym(il2cpp_handle, "il2cpp_assembly_get_image");
        g_il2cpp_runtime_invoke = (il2cpp_runtime_invoke_t)dlsym(il2cpp_handle, "il2cpp_runtime_invoke");
        
        if (class_from_name && class_get_method && domain_get && domain_get_assemblies && assembly_get_image && g_il2cpp_runtime_invoke) {
            void* domain = domain_get();
            size_t asm_count = 0;
            void* assemblies_ptr = domain_get_assemblies(domain, &asm_count);
            void** assemblies = (void**)assemblies_ptr;
            
            for (size_t i = 0; i < asm_count; i++) {
                void* image = assembly_get_image(assemblies[i]);
                if (!image) continue;
                
                // Procura classe "VibrationUtils" (namespace vazio = "")
                void* klass = class_from_name(image, "", "VibrationUtils");
                if (klass) {
                    NSLog(@"[MamoballDylib] Achou classe VibrationUtils no assembly %zu", i);
                    
                    void* kick_method = class_get_method(klass, "Kick", 0);
                    if (kick_method) {
                        g_KickMethodInfo = kick_method;
                        NSLog(@"[MamoballDylib] Kick MethodInfo: %p", kick_method);
                    }
                    
                    void* powerkick_method = class_get_method(klass, "PowerKick", 0);
                    if (powerkick_method) {
                        g_PowerKickMethodInfo = powerkick_method;
                        NSLog(@"[MamoballDylib] PowerKick MethodInfo: %p", powerkick_method);
                    }
                    break;
                }
            }
        } else {
            NSLog(@"[MamoballDylib] AVISO: Alguns exports IL2CPP não encontrados");
        }
    }
    
    if (!g_KickMethodInfo || !g_PowerKickMethodInfo || !g_il2cpp_runtime_invoke) {
        NSLog(@"[MamoballDylib] ERRO: MethodInfo ou runtime_invoke não resolvido");
    }
}

// Callback para dispatch_once_f
static void ResolveIL2CPPExportsCallback(void* context) {
    (void)context;
    ResolveIL2CPPExports();
}

// ============================================================
// Chama método via il2cpp_runtime_invoke (seguro)
// ============================================================
static void InvokeMethod(void* methodInfo, const char* name) {
    if (!g_il2cpp_runtime_invoke || !methodInfo) {
        NSLog(@"[MamoballDylib] %s: invoke não disponível", name);
        return;
    }
    
    void* exc = NULL;
    void* params[1] = { NULL };  // sem parâmetros
    
    NSLog(@"[MamoballDylib] Invocando %s...", name);
    void* result = g_il2cpp_runtime_invoke(methodInfo, NULL, params, &exc);
    
    if (exc) {
        NSLog(@"[MamoballDylib] %s: EXCEÇÃO: %p", name, exc);
    } else {
        NSLog(@"[MamoballDylib] %s: OK (result=%p)", name, result);
    }
}

// ============================================================
// Executa o macro: Kick() -> delay -> PowerKick()
// ============================================================
static void ExecuteKickMacro() {
    dispatch_once_f(&g_ResolveOnce, NULL, ResolveIL2CPPExportsCallback);
    
    if (!g_KickMethodInfo || !g_PowerKickMethodInfo || !g_il2cpp_runtime_invoke) {
        NSLog(@"[MamoballDylib] Funções não resolvidas, macro abortado");
        return;
    }
    
    // Chama Kick via runtime invoke (static = obj=NULL)
    InvokeMethod(g_KickMethodInfo, "Kick");
    
    usleep(16000);
    
    // Chama PowerKick via runtime invoke
    InvokeMethod(g_PowerKickMethodInfo, "PowerKick");
    
    NSLog(@"[MamoballDylib] Macro executado: Kick -> PowerKick");
}

// ============================================================
// Cria e mostra o botão flutuante na main thread
// ============================================================
static void SetupFloatingButton() {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow* keyWindow = [UIApplication sharedApplication].keyWindow;
        if (!keyWindow) {
            for (UIWindow* window in [UIApplication sharedApplication].windows) {
                if (window.windowLevel == UIWindowLevelNormal && !window.hidden && window.frame.size.width > 0) {
                    keyWindow = window;
                    break;
                }
            }
        }
        
        if (keyWindow) {
            [[FloatingButton sharedInstance] showInWindow:keyWindow];
            [[FloatingButton sharedInstance] setActionBlock:^{
                ExecuteKickMacro();
            }];
            NSLog(@"[MamoballDylib] Botão flutuante criado");
        } else {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), 
                          dispatch_get_main_queue(), ^{
                SetupFloatingButton();
            });
        }
    });
}

// ============================================================
// Constructor
// ============================================================
__attribute__((constructor))
static void MamoballDylib_Init() {
    NSLog(@"[MamoballDylib] Dylib carregada, agendando setup...");
    
    dispatch_async(dispatch_get_main_queue(), ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), 
                      dispatch_get_main_queue(), ^{
            SetupFloatingButton();
        });
    });
}

// ============================================================
// Destructor
// ============================================================
__attribute__((destructor))
static void MamoballDylib_Cleanup() {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[FloatingButton sharedInstance] remove];
    });
    NSLog(@"[MamoballDylib] Dylib descarregada");
}
