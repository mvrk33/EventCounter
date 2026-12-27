# Event Counter release rules.
# Keep this file minimal and additive. Most plugins bring their own rules; the
# ones below are missing from their libraries.

# Keep SourceFile/LineNumber for readable crash stack traces in release builds.
-keepattributes SourceFile,LineNumberTable

# flutter_local_notifications stores scheduled notifications as JSON with Gson,
# which finds classes, fields and generic types by reflection.
-keepattributes Signature,*Annotation*,InnerClasses,EnclosingMethod
-dontwarn sun.misc.**
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer
-keepclassmembers,allowobfuscation class * {
    @com.google.gson.annotations.SerializedName <fields>;
}
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
# Class names are stored with scheduled reminders, so they must stay the same
# between app versions, whatever the plugin's README says about rules.
-keep class com.dexterous.flutterlocalnotifications.models.** { *; }

# WorkManager (through home_widget) creates these by reflection.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.InputMerger { <init>(); }
