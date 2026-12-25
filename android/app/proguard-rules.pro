# PoolDeck Android R8 / ProGuard keep rules

# Flutter Play Store deferred components are unused by PoolDeck.
-dontwarn com.google.android.play.core.**

# Keep PoolDeck Activity and platform channels
-keep class io.github.beingnoability.pooldeck.** { *; }

# Keep Flutter embedding & FragmentActivity
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugin.** { *; }

# Keep local_auth & AndroidX Biometric
-keep class androidx.biometric.** { *; }
-keep class io.flutter.plugins.localauth.** { *; }

# Keep flutter_secure_storage & Tink crypto primitives
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class com.google.crypto.tink.** { *; }

# Keep Bonsoir mDNS / NSD callbacks
-keep class fr.skyost.bonsoir.** { *; }

# Keep file_selector plugin
-keep class dev.flutter.plugins.file_selector.** { *; }
-keep class io.flutter.plugins.file_selector.** { *; }
