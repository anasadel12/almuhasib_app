# R8 / ProGuard Hardening Rules for AlMuhasib Pro
-optimizationpasses 5
-dontusemixedcaseclassnames
-repackageclasses 'o'
-allowaccessmodification

# Keep Flutter & JNI bindings
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep SQLCipher native bindings
-keep class net.sqlcipher.** { *; }
-keep class net.sqlcipher.database.** { *; }
-keep class com.davidmartos96.sqflite_sqlcipher.** { *; }

# Keep Biometric / LocalAuth & Secure Storage
-keep class androidx.biometric.** { *; }
-keep class com.it_nomads.fluttersecurestorage.** { *; }

# Keep Google Sign-In & Drive Auth
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.errorprone.annotations.**

# Remove verbose debug logs in release APK
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
    public static int i(...);
}
