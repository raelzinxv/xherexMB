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
// PlayerController::GetMatchPlayer RVA: 0x34637AC
// ============================================================

static const uintptr_t OFFSET_PLAYERCONTROLLER_KICK      = 0x3465930;
static const uintptr_t OFFSET_GAMEPADLAYOUT_GETKICKSTATE = 0x32CF4A0;

// IL2CPP runtime exports
typedef void* (*il2cpp_class_from_name_t)(void* image, const char* namespaze, const char* name);
typedef void* (*il2cpp_class_get_method_from_name_t)(void* klass, const char* name, int argsCount);
typedef void* (*il2cpp_class_get_field_from_name_t)(void* klass, const char* name);
typedef void* (*il2cpp_field_static_get_value_t)(void* field, void* output);
typedef void* (*il2cpp_domain_get_t)(void);
typedef void* (*il2cpp_domain_get_assemblies_t)(void* domain, size_t* size);
typedef void* (*il2cpp_assembly_get_image_t)(void* assembly);
typedef void* (*il2cpp_runtime_invoke_t)(void* method, void* obj, void** params, void** exc);
typedef void* (*il2cpp_object_new_t)(void* klass);

static void* g_PlayerControllerClass = NULL;
static void* g_GamePadLayoutClass = NULL;
static void* g_KickMethod = NULL;
static void* g_GetKickStateMethod = NULL;
static void* g_IsMeMethod = NULL;
static void* g_GamePadLayoutInstanceField = NULL;
static void* g_PlayerControllerAllField = NULL;
static il2cpp_runtime_invoke_t g_il2cpp_runtime_invoke = NULL;
static il2cpp_object_new_t g_il2cpp_object_new = NULL;
static uintptr_t g_UnityFrameworkBase = 0;
static dispatch_once_t g_ResolveOnce = 0;

// Forward declaration
static void ResolveIL2CPPExportsCallback(void* context);

// ============================================================
// Resolve tudo via IL2CPP metadata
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
    if (!il2cpp_handle) il2cpp_handle = handle;
    
    if (il2cpp_handle) {
        il2cpp_class_from_name_t class_from_name = (il2cpp_class_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_from_name");
        il2cpp_class_get_method_from_name_t class_get_method = (il2cpp_class_get_method_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_method_from_name");
        il2cpp_class_get_field_from_name_t class_get_field = (il2cpp_class_get_field_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_field_from_name");
        il2cpp_field_static_get_value_t field_static_get = (il2cpp_field_static_get_value_t)dlsym(il2cpp_handle, "il2cpp_field_static_get_value");
        il2cpp_domain_get_t domain_get = (il2cpp_domain_get_t)dlsym(il2cpp_handle, "il2cpp_domain_get");
        il2cpp_domain_get_assemblies_t domain_get_assemblies = (il2cpp_domain_get_assemblies_t)dlsym(il2cpp_handle, "il2cpp_domain_get_assemblies");
        il2cpp_assembly_get_image_t assembly_get_image = (il2cpp_assembly_get_image_t)dlsym(il2cpp_handle, "il2cpp_assembly_get_image");
        g_il2cpp_runtime_invoke = (il2cpp_runtime_invoke_t)dlsym(il2cpp_handle, "il2cpp_runtime_invoke");
        g_il2cpp_object_new = (il2cpp_object_new_t)dlsym(il2cpp_handle, "il2cpp_object_new");
        
        if (class_from_name && class_get_method && class_get_field && field_static_get &&
            domain_get && domain_get_assemblies && assembly_get_image && g_il2cpp_runtime_invoke) {
            
            void* domain = domain_get();
            size_t asm_count = 0;
            void* assemblies_ptr = domain_get_assemblies(domain, &asm_count);
            void** assemblies = (void**)assemblies_ptr;
            
            for (size_t i = 0; i < asm_count; i++) {
                void* image = assembly_get_image(assemblies[i]);
                if (!image) continue;
                
                // Procura PlayerController
                if (!g_PlayerControllerClass) {
                    g_PlayerControllerClass = class_from_name(image, "", "PlayerController");
                    if (g_PlayerControllerClass) {
                        NSLog(@"[MamoballDylib] Achou PlayerController no assembly %zu", i);
                        
                        g_KickMethod = class_get_method(g_PlayerControllerClass, "Kick", 0);
                        g_IsMeMethod = class_get_method(g_PlayerControllerClass, "IsMe", 0);
                        g_PlayerControllerAllField = class_get_field(g_PlayerControllerClass, "ALL");
                        
                        if (g_KickMethod) NSLog(@"[MamoballDylib] PlayerController.Kick: %p", g_KickMethod);
                        if (g_IsMeMethod) NSLog(@"[MamoballDylib] PlayerController.IsMe: %p", g_IsMeMethod);
                        if (g_PlayerControllerAllField) NSLog(@"[MamoballDylib] PlayerController.ALL field: %p", g_PlayerControllerAllField);
                    }
                }
                
                // Procura GamePadLayout
                if (!g_GamePadLayoutClass) {
                    g_GamePadLayoutClass = class_from_name(image, "", "GamePadLayout");
                    if (g_GamePadLayoutClass) {
                        NSLog(@"[MamoballDylib] Achou GamePadLayout no assembly %zu", i);
                        
                        g_GetKickStateMethod = class_get_method(g_GamePadLayoutClass, "GetKickState", 0);
                        g_GamePadLayoutInstanceField = class_get_field(g_GamePadLayoutClass, "instance");
                        
                        if (g_GetKickStateMethod) NSLog(@"[MamoballDylib] GamePadLayout.GetKickState: %p", g_GetKickStateMethod);
                        if (g_GamePadLayoutInstanceField) NSLog(@"[MamoballDylib] GamePadLayout.instance field: %p", g_GamePadLayoutInstanceField);
                    }
                }
                
                if (g_PlayerControllerClass && g_GamePadLayoutClass) break;
            }
        } else {
            NSLog(@"[MamoballDylib] AVISO: Alguns exports IL2CPP não encontrados");
        }
    }
    
    if (!g_KickMethod || !g_il2cpp_runtime_invoke) {
        NSLog(@"[MamoballDylib] ERRO: Kick method ou runtime_invoke não resolvido");
    }
}

// Callback para dispatch_once_f
static void ResolveIL2CPPExportsCallback(void* context) {
    (void)context;
    ResolveIL2CPPExports();
}

// ============================================================
// Pega instância do PlayerController local (IsMe == true)
// ============================================================
static void* GetLocalPlayerController() {
    if (!g_PlayerControllerClass || !g_PlayerControllerAllField || !g_IsMeMethod || !g_il2cpp_runtime_invoke) {
        return NULL;
    }
    
    // Pega lista ALL (static field)
    void* all_list = NULL;
    // field_static_get_value escreve no ponteiro passado
    // Precisa chamar via runtime se não tiver função direta
    // Tentativa simples: usa o field offset
    return NULL; // Por enquanto retorna NULL, vamos usar outra abordagem
}

// ============================================================
// Chama Kick no PlayerController local
// ============================================================
static void InvokeKickOnLocalPlayer() {
    if (!g_KickMethod || !g_il2cpp_runtime_invoke) {
        NSLog(@"[MamoballDylib] Kick method ou invoke não disponível");
        return;
    }
    
    // Abordagem 1: Pega local player via GamePadLayout -> PlayerController
    if (g_GamePadLayoutInstanceField && g_GamePadLayoutClass) {
        // TODO: pegar instance field
    }
    
    // Abordagem 2: Itera PlayerController.ALL e acha IsMe
    // Por simplicidade, vamos tentar chamar Kick() direto no primeiro player
    // que responde IsMe == true
    
    // Como não temos acesso fácil à lista static, vamos usar
    // uma abordagem mais direta: pega o MyPlayerController do GameActivity
    // ou usa o fato de que o jogo passa o player no input
    
    // Fallback: tenta chamar no GamePadLayout.instance para setar kick state
    // e deixar o jogo processar naturalmente
    
    NSLog(@"[MamoballDylib] Tentando setar KickState no GamePadLayout...");
    
    // Pega GamePadLayout.instance
    void* gamepad_instance = NULL;
    if (g_GamePadLayoutInstanceField) {
        // field_static_get_value precisa ser chamado
        // Vamos usar uma abordagem mais simples: simular o toque no botão
    }
    
    // Abordagem mais robusta: acha o PlayerController que é "meu"
    // Vamos listar todos os PlayerController via reflection
    
    // Por enquanto, log para debug
    NSLog(@"[MamoballDylib] Precisa implementar busca do local player");
}

// ============================================================
// Executa o macro: seta kick state -> delay -> power kick state
// ============================================================
static void ExecuteKickMacro() {
    dispatch_once_f(&g_ResolveOnce, NULL, ResolveIL2CPPExportsCallback);
    
    if (!g_KickMethod || !g_il2cpp_runtime_invoke) {
        NSLog(@"[MamoballDylib] Funções não resolvidas, macro abortado");
        return;
    }
    
    // Estratégia: Usa GamePadLayout para setar o estado de kick
    // O jogo lê isso no ApplyKickState() do PlayerController
    
    // 1. Pega GamePadLayout.instance
    void* gamepad_instance = NULL;
    if (g_GamePadLayoutInstanceField) {
        // field_static_get_value
        typedef void (*field_get_t)(void* field, void* output);
        field_get_t field_get = (field_get_t)dlsym(dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD), "il2cpp_field_static_get_value");
        if (field_get) {
            field_get(g_GamePadLayoutInstanceField, &gamepad_instance);
            NSLog(@"[MamoballDylib] GamePadLayout.instance: %p", gamepad_instance);
        }
    }
    
    if (gamepad_instance && g_GetKickStateMethod) {
        // Seta kick state para KICK (2)
        // GamePadLayout tem mCurrentKickState field
        // Vamos tentar chamar o método que seta o estado
        // Ou setar o field diretamente
        
        void* kick_state_field = NULL;
        void* il2cpp_handle = dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD);
        if (!il2cpp_handle) il2cpp_handle = dlopen("UnityFramework", RTLD_LAZY | RTLD_NOLOAD);
        
        if (il2cpp_handle) {
            il2cpp_class_get_field_from_name_t class_get_field = (il2cpp_class_get_field_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_field_from_name");
            if (class_get_field) {
                kick_state_field = class_get_field(g_GamePadLayoutClass, "mCurrentKickState");
            }
        }
        
        if (kick_state_field) {
            // Escreve KICK (2) no field
            typedef void (*field_set_t)(void* field, void* obj, void* value);
            field_set_t field_set = (field_set_t)dlsym(dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD), "il2cpp_field_static_set_value");
            if (!field_set) field_set = (field_set_t)dlsym(dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD), "il2cpp_field_set_value");
            
            if (field_set) {
                int32_t kick_value = 2; // KickState.KICK = 2
                field_set(kick_state_field, gamepad_instance, &kick_value);
                NSLog(@"[MamoballDylib] Setei mCurrentKickState = KICK (2)");
            }
        }
    }
    
    // 2. Delay
    usleep(16000);
    
    // 3. Seta POWER_KICK (3)
    if (gamepad_instance) {
        void* il2cpp_handle = dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD);
        if (!il2cpp_handle) il2cpp_handle = dlopen("UnityFramework", RTLD_LAZY | RTLD_NOLOAD);
        
        if (il2cpp_handle) {
            il2cpp_class_get_field_from_name_t class_get_field = (il2cpp_class_get_field_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_field_from_name");
            if (class_get_field) {
                void* kick_state_field = class_get_field(g_GamePadLayoutClass, "mCurrentKickState");
                if (kick_state_field) {
                    typedef void (*field_set_t)(void* field, void* obj, void* value);
                    field_set_t field_set = (field_set_t)dlsym(dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD), "il2cpp_field_set_value");
                    if (field_set) {
                        int32_t powerkick_value = 3; // KickState.POWER_KICK = 3
                        field_set(kick_state_field, gamepad_instance, &powerkick_value);
                        NSLog(@"[MamoballDylib] Setei mCurrentKickState = POWER_KICK (3)");
                    }
                }
            }
        }
    }
    
    // 4. Também tenta chamar Kick() direto no PlayerController local
    // como fallback
    InvokeKickOnLocalPlayer();
    
    NSLog(@"[MamoballDylib] Macro executado: KickState -> PowerKickState");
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
