# Flutter / plugins ship their own consumer rules. Extra keeps for libraries
# that use reflection at runtime.

# flutter_local_notifications (Gson serialisation of scheduled notifications)
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.** { *; }
-keep class * extends com.google.gson.TypeAdapter

# Google Mobile Ads & UMP
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.android.ump.** { *; }

# Play Core (referenced by Flutter deferred components; not used here)
-dontwarn com.google.android.play.core.**
