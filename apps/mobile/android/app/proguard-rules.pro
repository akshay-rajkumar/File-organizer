# Flutter & plugin entrypoints
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn io.flutter.embedding.**

# Ordo Android storage plugin (MethodChannel reflection/binding)
-keep class com.ordo.android.** { *; }
-keep class com.ordo.filecleaner.** { *; }
-keep class io.github.akshayrajkumar.ordo.** { *; }

# flutter_secure_storage & KeyStore / Tink / BouncyCastle compatibility
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keepclassmembers class com.it_nomads.fluttersecurestorage.** { *; }
-dontwarn javax.crypto.**
-dontwarn com.google.crypto.tink.**

# Kotlin coroutines
-keepnames class kotlinx.coroutines.internal.MainDispatcherFactory {}
-keepnames class kotlinx.coroutines.CoroutineExceptionHandler {}
-keepclassmembers class kotlinx.coroutines.** {
    volatile <fields>;
}
-dontwarn kotlinx.coroutines.**

# AndroidX Media3 Transformer & ExifInterface
-keep class androidx.media3.transformer.** { *; }
-keep class androidx.media3.effect.** { *; }
-keep class androidx.exifinterface.media.** { *; }
-dontwarn androidx.media3.**

# Bundled Google ML Kit Text Recognition
-keep class com.google.mlkit.** { *; }
-keepclassmembers class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**
