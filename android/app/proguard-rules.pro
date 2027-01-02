# ProGuard / R8 Rules untuk Notify (Flutter + Android Release Optimization)

# Flutter embedding & plugin bridge
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn io.flutter.embedding.**
-dontwarn io.flutter.plugin.**

# flutter_local_notifications (scheduled notifications, BootReceiver & Gson serialization)
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class * extends com.google.gson.reflect.TypeToken
-keep public class * implements java.lang.reflect.Type

# Native PDF viewer (pdfrx / pdfium) & SQLite (drift / sqlite3)
-keep class jp.espresso3389.pdfrx.** { *; }
-dontwarn jp.espresso3389.pdfrx.**
-keep class org.sqlite.** { *; }
-dontwarn org.sqlite.**

# Deep links & OAuth callback (app_links / supabase_flutter)
-keep class com.llfbandit.app_links.** { *; }
-dontwarn com.llfbandit.app_links.**

# File picker & connectivity
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-dontwarn com.mr.flutter.plugin.filepicker.**
-keep class dev.fluttercommunity.plus.connectivity.** { *; }
-dontwarn dev.fluttercommunity.plus.connectivity.**

# Kotlin coroutines & metadata
-keepattributes RuntimeVisibleAnnotations, RuntimeInvisibleAnnotations
-dontwarn kotlinx.coroutines.**
-dontwarn kotlin.**
