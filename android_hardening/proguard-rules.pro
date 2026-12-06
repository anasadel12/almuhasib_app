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
-dontwarn net.sqlcipher.**

# Keep Biometric / LocalAuth, Secure Storage, MLKit, CameraX, Printing
-keep class androidx.biometric.** { *; }
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class androidx.camera.** { *; }
-keep class net.nfet.flutter.printing.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn androidx.camera.**

# Keep Google Sign-In & Drive Auth
-keep class com.google.android.gms.** { *; }
-keep class com.google.api.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn com.google.j2objc.annotations.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
-dontwarn javax.annotation.**
-dontwarn javax.naming.**
-dontwarn com.sun.jna.**
-dontwarn okhttp3.**

# Remove verbose debug logs in release APK
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
    public static int i(...);
}
