// Built against the Godot 4.6 public GDExtension C interface on Windows x64.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include "gdextension_interface.h"

_Static_assert(sizeof(void *) == 8, "Build the Windows x64 extension with a 64-bit compiler.");

// Godot supplies the main HWND. Reject child windows and windows from other processes.
static GDExtensionBool window_visibility(int64_t handle, int set, GDExtensionBool show, GDExtensionBool activate) {
    HWND window = (HWND)(intptr_t)handle;
    DWORD pid = 0;
    if (!GetWindowThreadProcessId(window, &pid) || pid != GetCurrentProcessId()
            || GetAncestor(window, GA_ROOT) != window) return 0;
    if (!set) return IsWindowVisible(window) != 0;
    if (!show) {
        ShowWindow(window, SW_HIDE);
        return !IsWindowVisible(window);
    }
    // Restore the Windows placement recorded before minimization, including its normal bounds.
    int command = IsIconic(window) ? (activate ? SW_RESTORE : SW_SHOWNOACTIVATE)
                                   : (activate ? SW_SHOW : SW_SHOWNA);
    ShowWindow(window, command);
    return IsWindowVisible(window) && !IsIconic(window);
}

#define DECLARE(id, type) static GDExtensionInterface##type id;
#define INTERFACE(F) \
    F(string_name_new_with_latin1_chars, StringNameNewWithLatin1Chars) \
    F(string_new_with_utf8_chars, StringNewWithUtf8Chars) \
    F(variant_get_ptr_destructor, VariantGetPtrDestructor) \
    F(get_variant_from_type_constructor, GetVariantFromTypeConstructor) \
    F(get_variant_to_type_constructor, GetVariantToTypeConstructor) \
    F(variant_get_type, VariantGetType) \
    F(global_get_singleton, GlobalGetSingleton) \
    F(classdb_get_method_bind, ClassdbGetMethodBind) \
    F(object_method_bind_ptrcall, ObjectMethodBindPtrcall) \
    F(classdb_construct_object2, ClassdbConstructObject2) \
    F(object_set_instance, ObjectSetInstance) \
    F(object_destroy, ObjectDestroy) \
    F(classdb_register_extension_class4, ClassdbRegisterExtensionClass4) \
    F(classdb_register_extension_class_method, ClassdbRegisterExtensionClassMethod) \
    F(classdb_unregister_extension_class, ClassdbUnregisterExtensionClass)
INTERFACE(DECLARE)

// The x64 ABI stores StringName and String in one aligned pointer each.
typedef struct { void *storage; } GodotName;
enum Name {
    BRIDGE, BASE, SINGLETON, ENGINE, REGISTER, UNREGISTER, NOTIFY,
    QUERY, SET, WINDOW_HANDLE, SHOW, ACTIVATE, EMPTY, NAME_COUNT
};
static const char *const names_text[NAME_COUNT] = {
    "BuddyTrayWindowBridge", "Object", "BuddyTrayWindow", "Engine", "register_singleton",
    "unregister_singleton", "notification", "is_visible", "set_visible", "handle", "show", "activate", ""
};
static GodotName names[NAME_COUNT];
static GDExtensionClassLibraryPtr library;
static GDExtensionObjectPtr engine, singleton;
static GDExtensionTypeFromVariantConstructorFunc read_int, read_bool;
static GDExtensionVariantFromTypeConstructorFunc write_bool;

static void ptrcall(void *operation, GDExtensionClassInstancePtr instance,
        const GDExtensionConstTypePtr *args, GDExtensionTypePtr result) {
    (void)instance;
    int set = operation != NULL;
    *(GDExtensionBool *)result = window_visibility(*(const int64_t *)args[0], set,
            set && *(const GDExtensionBool *)args[1], set && *(const GDExtensionBool *)args[2]);
}

static void call(void *operation, GDExtensionClassInstancePtr instance, const GDExtensionConstVariantPtr *args,
        GDExtensionInt count, GDExtensionVariantPtr result, GDExtensionCallError *error) {
    (void)instance;
    int expected = operation ? 3 : 1;
    GDExtensionBool show = 0, activate = 0, value = 0;
    int64_t handle = 0;
    error->error = GDEXTENSION_CALL_OK;
    if (count != expected) {
        error->error = count > expected ? GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS : GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS;
        error->expected = expected;
        goto done;
    }
    for (int i = 0; i < expected; i++) {
        GDExtensionVariantType type = i ? GDEXTENSION_VARIANT_TYPE_BOOL : GDEXTENSION_VARIANT_TYPE_INT;
        if (variant_get_type(args[i]) != type) {
            error->error = GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
            error->argument = i;
            error->expected = type;
            goto done;
        }
    }
    read_int(&handle, (void *)args[0]);
    if (operation) {
        read_bool(&show, (void *)args[1]);
        read_bool(&activate, (void *)args[2]);
    }
    value = window_visibility(handle, operation != NULL, show, activate);
done:
    write_bool(result, &value);
}

static void bind_method(int set) {
    GodotName empty_string;
    string_new_with_utf8_chars(&empty_string, "");
    GDExtensionPropertyInfo boolean = {
        .type = GDEXTENSION_VARIANT_TYPE_BOOL, .name = &names[EMPTY],
        .class_name = &names[EMPTY], .hint_string = &empty_string, .usage = 6
    };
    GDExtensionPropertyInfo args[] = { boolean, boolean, boolean };
    args[0].type = GDEXTENSION_VARIANT_TYPE_INT;
    args[0].name = &names[WINDOW_HANDLE];
    args[1].name = &names[SHOW];
    args[2].name = &names[ACTIVATE];
    GDExtensionClassMethodArgumentMetadata metadata[] = { GDEXTENSION_METHOD_ARGUMENT_METADATA_INT_IS_INT64, 0, 0 };
    GDExtensionClassMethodInfo method = {
        .name = &names[set ? SET : QUERY], .method_userdata = set ? &names[SET] : NULL,
        .method_flags = GDEXTENSION_METHOD_FLAGS_DEFAULT, .call_func = call, .ptrcall_func = ptrcall,
        .argument_count = set ? 3u : 1u, .arguments_info = args, .arguments_metadata = metadata,
        .has_return_value = 1, .return_value_info = &boolean
    };
    classdb_register_extension_class_method(library, &names[BRIDGE], &method);
    variant_get_ptr_destructor(GDEXTENSION_VARIANT_TYPE_STRING)(&empty_string);
}

static GDExtensionObjectPtr create_instance(void *data, GDExtensionBool notify) {
    (void)data;
    GDExtensionObjectPtr obj = classdb_construct_object2(&names[BASE]);
    object_set_instance(obj, &names[BRIDGE], obj);
    if (notify) {
        int64_t postinitialize = 0;
        GDExtensionBool reversed = 0;
        const void *args[] = { &postinitialize, &reversed };
        object_method_bind_ptrcall(classdb_get_method_bind(&names[BASE], &names[NOTIFY], 4023243586LL), obj, args, NULL);
    }
    return obj;
}

static void free_instance(void *data, GDExtensionClassInstancePtr instance) { (void)data; (void)instance; }

static void initialize(void *data, GDExtensionInitializationLevel level) {
    (void)data;
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    for (int i = 0; i < NAME_COUNT; i++) string_name_new_with_latin1_chars(&names[i], names_text[i], 0);
    read_int = get_variant_to_type_constructor(GDEXTENSION_VARIANT_TYPE_INT);
    read_bool = get_variant_to_type_constructor(GDEXTENSION_VARIANT_TYPE_BOOL);
    write_bool = get_variant_from_type_constructor(GDEXTENSION_VARIANT_TYPE_BOOL);
    GDExtensionClassCreationInfo4 info = {
        .is_exposed = 1, .create_instance_func = create_instance, .free_instance_func = free_instance
    };
    classdb_register_extension_class4(library, &names[BRIDGE], &names[BASE], &info);
    bind_method(0);
    bind_method(1);
    engine = global_get_singleton(&names[ENGINE]);
    singleton = create_instance(NULL, 1);
    const void *args[] = { &names[SINGLETON], &singleton };
    object_method_bind_ptrcall(classdb_get_method_bind(&names[ENGINE], &names[REGISTER], 965313290), engine, args, NULL);
}

static void deinitialize(void *data, GDExtensionInitializationLevel level) {
    (void)data;
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    const void *args[] = { &names[SINGLETON] };
    object_method_bind_ptrcall(classdb_get_method_bind(&names[ENGINE], &names[UNREGISTER], 3304788590LL), engine, args, NULL);
    object_destroy(singleton);
    classdb_unregister_extension_class(library, &names[BRIDGE]);
    GDExtensionPtrDestructor destroy_name = variant_get_ptr_destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    for (int i = 0; i < NAME_COUNT; i++) destroy_name(&names[i]);
}

__declspec(dllexport) GDExtensionBool buddy_tray_init(GDExtensionInterfaceGetProcAddress get_proc,
        GDExtensionClassLibraryPtr lib, GDExtensionInitialization *init) {
#define LOAD(id, type) id = (GDExtensionInterface##type)(void *)get_proc(#id); if (!id) return 0;
    INTERFACE(LOAD)
#undef LOAD
    library = lib;
    init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    init->initialize = initialize;
    init->deinitialize = deinitialize;
    init->userdata = NULL;
    return 1;
}
