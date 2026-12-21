# ML Kit referencia opcionalmente firebase-iid, el cual se excluye en build.gradle.kts
# porque firebase_messaging usa la versión moderna de Firebase Installations.
-dontwarn com.google.firebase.iid.FirebaseInstanceId

# Conservar todas las clases nativas/JNI y registradores por reflexión de Google ML Kit
-keep class com.google.mlkit.** { *; }
-keep class com.google_mlkit_commons.** { *; }
-keep class com.google_mlkit_image_labeling.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
