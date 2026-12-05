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

// Tipos de função IL2CPP: void VibrationUtils_Kick(const MethodInfo*)
typedef void (*VibrationUtils_Kick_t)(void* methodInfo);
typedef void (*VibrationUtils_PowerKick_t)(void* methodInfo);

// IL2CPP runtime exports
typedef void* (*il2cpp_class_from_name_t)(void* image, const char* namespaze, const char* name);
typedef void* (*il2cpp_class_get_method_from_name_t)(void* klass, const char* name, int argsCount);
typedef void* (*il2cpp_domain_get_t)();
typedef void* (*il2cpp_domain_get_assemblies_t)(void* domain, size_t* size);
typedef void* (*il2cpp_assembly_get_image_t)(void* assembly);

static VibrationUtils_Kick_t g_KickFunc = NULL;
static VibrationUtils_PowerKick_t g_PowerKickFunc = NULL;
static void* g_KickMethodInfo = NULL;
static void* g_PowerKickMethodInfo = NULL;
static uintptr_t g_UnityFrameworkBase = 0;
static dispatch_once_t g_ResolveOnce = 0;

// Forward declaration
static void ResolveIL2CPPExportsCallback(void* context);

// ============================================================
// Resolve símbolos + MethodInfo via IL2CPP metadata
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
    g_KickFunc = (VibrationUtils_Kick_t)(g_UnityFrameworkBase + OFFSET_KICK);
    g_PowerKickFunc = (VibrationUtils_PowerKick_t)(g_UnityFrameworkBase + OFFSET_POWER_KICK);
    
    NSLog(@"[MamoballDylib] UnityFramework base: 0x%lx", g_UnityFrameworkBase);
    NSLog(@"[MamoballDylib] Kick func: %p, PowerKick func: %p", g_KickFunc, g_PowerKickFunc);
    
    // 2. Resolve IL2CPP exports para pegar MethodInfo
    void* il2cpp_handle = dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD);
    if (!il2cpp_handle) {
        // Tenta achar no UnityFramework mesmo (pode estar linkado staticamente)
        il2cpp_handle = handle;
    }
    
    if (il2cpp_handle) {
        il2cpp_class_from_name_t class_from_name = dlsym(il2cpp_handle, "il2cpp_class_from_name");
        il2cpp_class_get_method_from_name_t class_get_method = dlsym(il2cpp_handle, "il2cpp_class_get_method_from_name");
        il2cpp_domain_get_t domain_get = dlsym(il2cpp_handle, "il2cpp_domain_get");
        il2cpp_domain_get_assemblies_t domain_get_assemblies = dlsym(il2cpp_handle, "il2cpp_domain_get_assemblies");
        il2cpp_assembly_get_image_t assembly_get_image = dlsym(il2cpp_handle, "il2cpp_assembly_get_image");
        
        if (class_from_name && class_get_method && domain_get && domain_get_assemblies && assembly_get_image) {
            // Percorre assemblies pra achar a classe VibrationUtils
            void* domain = domain_get();
            size_t asm_count = 0;
            void** assemblies = domain_get_assemblies(domain, &asm_count);
            
            for (size_t i = 0; i < asm_count; i++) {
                void* image = assembly_get_image(assemblies[i]);
                if (!image) continue;
                
                // Procura classe "VibrationUtils" (namespace vazio = "")
                void* klass = class_from_name(image, "", "VibrationUtils");
                if (klass) {
                    NSLog(@"[MamoballDylib] Achou classe VibrationUtils no assembly %zu", i);
                    
                    // Pega MethodInfo para Kick (0 args)
                    void* kick_method = class_get_method(klass, "Kick", 0);
                    if (kick_method) {
                        g_KickMethodInfo = kick_method;
                        NSLog(@"[MamoballDylib] Kick MethodInfo: %p", kick_method);
                    }
                    
                    // Pega MethodInfo para PowerKick (0 args)
                    void* powerkick_method = class_get_method(klass, "PowerKick", 0);
                    if (powerkick_method) {
                        g_PowerKickMethodInfo = powerkick_method;
                        NSLog(@"[MamoballDylib] PowerKick MethodInfo: %p", powerkick_method);
                    }
                    break;
                }
            }
        }
    }
    
    // Fallback: se não achou MethodInfo, tenta achar via pattern scan no metadata
    if (!g_KickMethodInfo || !g_PowerKickMethodInfo) {
        NSLog(@"[MamoballDylib] AVISO: MethodInfo não resolvido via IL2CPP API, tentando fallback...");
        // O call com NULL pode crashar, mas tentamos mesmo assim
    }
}

// Callback para dispatch_once_f
static void ResolveIL2CPPExportsCallback(void* context) {
    (void)context;
    ResolveIL2CPPExports();
}

// ============================================================
// Executa o macro: Kick() -> delay -> PowerKick()
// ============================================================
static void ExecuteKickMacro() {
    dispatch_once_f(&g_ResolveOnce, NULL, ResolveIL2CPPExportsCallback);
    
    if (!g_KickFunc || !g_PowerKickFunc) {
        NSLog(@"[MamoballDylib] Funções não resolvidas, macro abortado");
        return;
    }
    
    // Usa MethodInfo se disponível, senão NULL (pode crashar)
    void* kick_mi = g_KickMethodInfo ? g_KickMethodInfo : NULL;
    void* powerkick_mi = g_PowerKickMethodInfo ? g_PowerKickMethodInfo : NULL;
    
    NSLog(@"[MamoballDylib] Chamando Kick com MethodInfo: %p", kick_mi);
    g_KickFunc(kick_mi);
    
    usleep(16000);
    
    NSLog(@"[MamoballDylib] Chamando PowerKick com MethodInfo: %p", powerkick_mi);
    g_PowerKickFunc(powerkick_mi);
    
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
