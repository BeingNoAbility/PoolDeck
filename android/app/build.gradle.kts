import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

data class ChannelSigningCredentials(
    val channelLabel: String,
    val storePath: String?,
    val storePassword: String?,
    val keyAlias: String?,
    val keyPassword: String?,
) {
    private val fields = listOf(storePath, storePassword, keyAlias, keyPassword)
    val isComplete: Boolean get() = fields.all { !it.isNullOrBlank() }
    val isPartial: Boolean get() = fields.any { !it.isNullOrBlank() } && !isComplete
}

fun loadChannelSigning(
    channelLabel: String,
    propsFileName: String,
    envPrefix: String,
): ChannelSigningCredentials {
    val props = Properties().apply {
        val propsFile = rootProject.file(propsFileName)
        if (propsFile.exists()) {
            FileInputStream(propsFile).use { load(it) }
        }
    }
    return ChannelSigningCredentials(
        channelLabel = channelLabel,
        storePath = System.getenv("${envPrefix}_PATH")?.takeIf { it.isNotBlank() }
            ?: props.getProperty("storeFile")?.takeIf { it.isNotBlank() },
        storePassword = System.getenv("${envPrefix}_PASSWORD")?.takeIf { it.isNotBlank() }
            ?: props.getProperty("storePassword")?.takeIf { it.isNotBlank() },
        keyAlias = System.getenv("${envPrefix}_ALIAS")?.takeIf { it.isNotBlank() }
            ?: props.getProperty("keyAlias")?.takeIf { it.isNotBlank() },
        keyPassword = System.getenv("${envPrefix}_KEY_PASSWORD")?.takeIf { it.isNotBlank() }
            ?: props.getProperty("keyPassword")?.takeIf { it.isNotBlank() },
    )
}

// Strict per-channel keystore isolation (ZERO automatic fallback between GitHub & Play):
// - githubRelease reads ONLY POOLDECK_KEYSTORE_* or android/key.properties
// - playRelease reads ONLY POOLDECK_PLAY_KEYSTORE_* or android/play-key.properties
val githubSigning = loadChannelSigning(
    channelLabel = "GitHub",
    propsFileName = "key.properties",
    envPrefix = "POOLDECK_KEYSTORE",
)
// Support legacy POOLDECK_KEY_ALIAS / POOLDECK_KEY_PASSWORD alongside POOLDECK_KEYSTORE_ALIAS / _KEY_PASSWORD.
val effectiveGithubSigning = githubSigning.copy(
    keyAlias = System.getenv("POOLDECK_KEY_ALIAS")?.takeIf { it.isNotBlank() }
        ?: githubSigning.keyAlias,
    keyPassword = System.getenv("POOLDECK_KEY_PASSWORD")?.takeIf { it.isNotBlank() }
        ?: githubSigning.keyPassword,
)

val playSigning = loadChannelSigning(
    channelLabel = "Google Play",
    propsFileName = "play-key.properties",
    envPrefix = "POOLDECK_PLAY_KEYSTORE",
).let { base ->
    base.copy(
        keyAlias = System.getenv("POOLDECK_PLAY_KEY_ALIAS")?.takeIf { it.isNotBlank() }
            ?: base.keyAlias,
        keyPassword = System.getenv("POOLDECK_PLAY_KEY_PASSWORD")?.takeIf { it.isNotBlank() }
            ?: base.keyPassword,
    )
}

val allowDebugReleaseSigning =
    (project.findProperty("allowDebugReleaseSigning")?.toString()?.equals("true", ignoreCase = true) == true) ||
        (System.getenv("ALLOW_DEBUG_RELEASE_SIGNING")?.equals("true", ignoreCase = true) == true)

val requestedReleaseTasks =
    gradle.startParameter.taskNames.filter { it.contains("Release", ignoreCase = true) }

val isPlayReleaseRequested = requestedReleaseTasks.any { task ->
    task.contains("Play", ignoreCase = true) || !task.contains("Github", ignoreCase = true)
}
val isGithubReleaseRequested = requestedReleaseTasks.any { task ->
    task.contains("Github", ignoreCase = true) || !task.contains("Play", ignoreCase = true)
}

if (isGithubReleaseRequested && effectiveGithubSigning.isPartial) {
    throw GradleException(
        "Incomplete GitHub Release signing configuration. Provide all 4 values in " +
            "POOLDECK_KEYSTORE_PATH/PASSWORD + POOLDECK_KEY_ALIAS/KEY_PASSWORD or android/key.properties " +
            "(see docs/RELEASE_SIGNING.md).",
    )
}
if (isPlayReleaseRequested && playSigning.isPartial) {
    throw GradleException(
        "Incomplete Google Play Release signing configuration. Provide all 4 values in " +
            "POOLDECK_PLAY_KEYSTORE_PATH/PASSWORD + POOLDECK_PLAY_KEY_ALIAS/KEY_PASSWORD or " +
            "android/play-key.properties (see docs/RELEASE_SIGNING.md).",
    )
}

if (isGithubReleaseRequested && !effectiveGithubSigning.isComplete && !allowDebugReleaseSigning) {
    throw GradleException(
        "Refusing to build an unsigned/debug-signed GitHub Release APK. " +
            "Configure POOLDECK_KEYSTORE_PATH/PASSWORD + POOLDECK_KEY_ALIAS/KEY_PASSWORD " +
            "(or android/key.properties) per docs/RELEASE_SIGNING.md, or pass " +
            "-PallowDebugReleaseSigning=true ONLY for non-production CI/local tests.",
    )
}
if (isPlayReleaseRequested && !playSigning.isComplete && !allowDebugReleaseSigning) {
    throw GradleException(
        "Refusing to build an unsigned/debug-signed Google Play Release bundle. " +
            "Configure POOLDECK_PLAY_KEYSTORE_PATH/PASSWORD + POOLDECK_PLAY_KEY_ALIAS/KEY_PASSWORD " +
            "(or android/play-key.properties) per docs/RELEASE_SIGNING.md — PoolDeck NEVER falls back " +
            "to the GitHub keystore for Play builds. Pass -PallowDebugReleaseSigning=true ONLY for " +
            "non-production CI/local tests.",
    )
}

android {
    namespace = "io.github.beingnoability.pooldeck"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.beingnoability.pooldeck"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appName"] = "PoolDeck"
    }

    flavorDimensions += "channel"
    productFlavors {
        create("play") {
            dimension = "channel"
            manifestPlaceholders["appName"] = "PoolDeck"
        }
        create("github") {
            dimension = "channel"
            applicationIdSuffix = ".github"
            manifestPlaceholders["appName"] = "PoolDeck"
        }
    }

    signingConfigs {
        if (effectiveGithubSigning.isComplete) {
            create("githubRelease") {
                storeFile = file(effectiveGithubSigning.storePath!!)
                storePassword = effectiveGithubSigning.storePassword
                keyAlias = effectiveGithubSigning.keyAlias
                keyPassword = effectiveGithubSigning.keyPassword
            }
        }
        if (playSigning.isComplete) {
            create("playRelease") {
                storeFile = file(playSigning.storePath!!)
                storePassword = playSigning.storePassword
                keyAlias = playSigning.keyAlias
                keyPassword = playSigning.keyPassword
            }
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appName"] = "PoolDeck Dev"
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            ndk {
                debugSymbolLevel = "SYMBOL_TABLE"
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        when (variant.flavorName) {
            "play" -> {
                if (playSigning.isComplete) {
                    variant.signingConfig.setConfig(
                        android.signingConfigs.getByName("playRelease"),
                    )
                } else if (allowDebugReleaseSigning) {
                    variant.signingConfig.setConfig(
                        android.signingConfigs.getByName("debug"),
                    )
                }
            }
            "github" -> {
                if (effectiveGithubSigning.isComplete) {
                    variant.signingConfig.setConfig(
                        android.signingConfigs.getByName("githubRelease"),
                    )
                } else if (allowDebugReleaseSigning) {
                    variant.signingConfig.setConfig(
                        android.signingConfigs.getByName("debug"),
                    )
                }
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
