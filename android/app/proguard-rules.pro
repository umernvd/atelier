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

# Keep Play Core library classes for Flutter deferred components (R8 strips them otherwise).
-keep class com.google.android.play.core.splitcompat.** { *; }
-keep class com.google.android.play.core.splitinstall.** { *; }
-keep class com.google.android.play.core.tasks.** { *; }
