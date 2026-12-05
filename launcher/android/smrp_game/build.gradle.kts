plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
}

val clientCheckout = file(providers.gradleProperty("smrpClientDir").get())
val clientSource = clientCheckout.resolve("app/src/main")
val runtimeDir = providers.gradleProperty("smrpRuntimeDir").orNull?.let { file(it) }
val gameSources = layout.buildDirectory.dir("generated/smrp/java")
val runtimeLibraries = layout.buildDirectory.dir("generated/smrp/jniLibs")

check(clientSource.resolve("cpp/CMakeLists.txt").isFile) {
    "smrpClientDir must point to the SMRP Android client checkout."
}
runtimeDir?.let {
    check(it.resolve("assets/assetfile.txt").isFile &&
        it.resolve("jniLibs/arm64-v8a/libGTASA.so").isFile) {
        "smrpRuntimeDir must contain assets/assetfile.txt and jniLibs/arm64-v8a/libGTASA.so."
    }
}

val stageSmrpSources by tasks.registering(Sync::class) {
    from(clientSource.resolve("java")) {
        include("com/nvidia/**", "com/samp/**", "com/wardrumstudios/**")
        include("com/smrp/launcher/launcher/GameCrashReporter.kt")
        filesMatching("com/samp/mobile/game/ui/LoadingScreen.kt") {
            filter { line ->
                when {
                    line.startsWith("import com.smrp.launcher.config.AppConstants") -> ""
                    line.trimStart().startsWith("private val serverEndpoint =") ->
                        "    private val serverEndpoint = activity.intent.getStringExtra(\"athlon.serverAddress\").orEmpty()"
                    else -> line
                }
            }
        }
    }
    into(gameSources)
}

val stageRuntimeLibraries by tasks.registering(Sync::class) {
    runtimeDir?.let {
        from(it.resolve("jniLibs")) {
            include("arm64-v8a/**")
            exclude("**/libsamp.so", "**/libbass.so", "**/libshadowhook.so", "**/libc++_shared.so")
        }
    }
    into(runtimeLibraries)
}

android {
    namespace = "com.smrp.launcher"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    defaultConfig {
        minSdk = 24
        ndk { abiFilters.add("arm64-v8a") }
        externalNativeBuild {
            cmake {
                arguments.add("-DSMRP_CPP_ROOT=${clientSource.resolve("cpp").invariantSeparatorsPath}")
                val compatibilityHeader = file("src/main/cpp/ndk_compat.h").invariantSeparatorsPath
                cppFlags.addAll(listOf("-include", "\"$compatibilityHeader\""))
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures { prefab = true }

    sourceSets.getByName("main") {
        java.srcDir(gameSources.get().asFile)
        res.srcDir(clientSource.resolve("res"))
        runtimeDir?.let {
            assets.srcDir(it.resolve("assets"))
            jniLibs.srcDir(runtimeLibraries.get().asFile)
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
    sourceSets.getByName("main").kotlin.srcDir(gameSources.get().asFile)
}

tasks.named("preBuild").configure {
    dependsOn(stageSmrpSources)
    if (runtimeDir != null) dependsOn(stageRuntimeLibraries)
}

dependencies {
    implementation("androidx.appcompat:appcompat:1.6.1")
    implementation("androidx.constraintlayout:constraintlayout:2.1.4")
    implementation("androidx.recyclerview:recyclerview:1.3.2")
    implementation("com.google.android.material:material:1.12.0")
    implementation("com.intuit.sdp:sdp-android:1.1.0")
    implementation("com.bytedance.android:shadowhook:1.0.9")
    implementation("io.coil-kt:coil:2.7.0")
    implementation("io.coil-kt:coil-gif:2.7.0")
}
