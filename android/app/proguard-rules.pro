# Keep metadata needed by reflection/serialization.
-keepattributes Signature,*Annotation*

# Supabase stack (GoTrue/PostgREST/Realtime/Storage) can use reflection.
-keep class io.supabase.** { *; }
-dontwarn io.supabase.**
-keep class io.github.jan.supabase.** { *; }
-dontwarn io.github.jan.supabase.**

# Keep generated serializers if you add json_serializable/kotlinx serialization.
-keep class **$$serializer { *; }
-keepclassmembers class * {
    *** Companion;
}

# Keep Flutter plugin registrant and embedded engine hooks.
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-keep class io.flutter.embedding.** { *; }
