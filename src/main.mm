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
// MethodInfo* pode ser NULL para métodos estáticos sem parâmetros
typedef void (*VibrationUtils_Kick_t)(void*);
typedef void (*VibrationUtils_PowerKick_t)(void*);

static VibrationUtils_Kick_t g_KickFunc = NULL;
static VibrationUtils_PowerKick_t g_PowerKickFunc = NULL;
static uintptr_t g_UnityFrameworkBase = 0;
static dispatch_once_t g_ResolveOnce = 0;

// Forward declaration for dispatch_once_f
static void ResolveIL2CPPExportsCallback(void* context);

// ============================================================
// Resolve símbolos no UnityFramework via dlopen + offset RVA
// ============================================================
static void ResolveIL2CPPExports() {
    if (g_UnityFrameworkBase) return;
    
    // Tenta abrir o UnityFramework já carregado no processo
    void* handle = dlopen("UnityFramework", RTLD_LAZY | RTLD_NOLOAD);
    
    if (!handle) {
        // Caminhos possíveis no bundle do app
        const char* searchPaths[] = {
            "@executable_path/Frameworks/UnityFramework.framework/UnityFramework",
        };
        
        for (size_t i = 0; i < sizeof(searchPaths)/sizeof(searchPaths[0]); i++) {
            handle = dlopen(searchPaths[i], RTLD_LAZY);
            if (handle) break;
        }
    }
    
    // Fallback: varre todas as imagens carregadas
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
    NSLog(@"[MamoballDylib] Kick: %p, PowerKick: %p", g_KickFunc, g_PowerKickFunc);
    
    // Validação básica - cast para void* para dladdr
    Dl_info info;
    if (dladdr((void*)g_KickFunc, &info) && dladdr((void*)g_PowerKickFunc, &info)) {
        NSLog(@"[MamoballDylib] Funções validadas no módulo: %s", info.dli_fname);
    }
}

// Callback para dispatch_once_f (precisa ser função C, não block)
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
    
    // Chama Kick()
    g_KickFunc(NULL);
    
    // Delay de ~1 frame (16ms) pra engine processar
    usleep(16000);
    
    // Chama PowerKick()
    g_PowerKickFunc(NULL);
    
    NSLog(@"[MamoballDylib] Macro executado: Kick -> PowerKick");
}

// ============================================================
// Cria e mostra o botão flutuante na main thread
// ============================================================
static void SetupFloatingButton() {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow* keyWindow = [UIApplication sharedApplication].keyWindow;
        if (!keyWindow) {
            // Tenta achar a window principal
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
            // Retenta em 500ms se window ainda não existe
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), 
                          dispatch_get_main_queue(), ^{
                SetupFloatingButton();
            });
        }
    });
}

// ============================================================
// Constructor: roda automaticamente quando a dylib é carregada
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
// Destructor: cleanup se a dylib for descarregada
// ============================================================
__attribute__((destructor))
static void MamoballDylib_Cleanup() {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[FloatingButton sharedInstance] remove];
    });
    NSLog(@"[MamoballDylib] Dylib descarregada");
}
