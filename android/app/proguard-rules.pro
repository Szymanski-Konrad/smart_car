# ProGuard/R8 rules for release builds.
# App code is kept by default via Flutter's generated rules; add app-specific
# keeps here when enabling obfuscation-sensitive features.

# Flutter
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Kotlin
-keep class kotlin.Metadata { *; }
-dontwarn kotlin.**

# Android Auto (androidx.car.app)
-keep class androidx.car.app.** { *; }
-dontwarn androidx.car.app.**

# Google Play Services / location
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# sqlite3 / drift native bindings
-keep class com.sun.jna.** { *; }
-dontwarn com.sun.jna.**
