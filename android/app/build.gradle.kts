plugins {
    id("com.android.application") version "9.5.3"
}

android {
    namespace = "ru.pixdev.labid"
    compileSdk = 37
    defaultConfig {
        applicationId = "ru.pixdev.labid"
        minSdk = 30
        targetSdk = 37
        versionCode = providers.gradleProperty("versionCode").orNull?.toInt() ?: 31
        versionName = providers.gradleProperty("versionName").orNull ?: "1.3.4"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
kotlin { jvmToolchain(21); compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }

// Package the same license and WebView scripts on both platforms.
abstract class CopySharedAssets : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.NAME_ONLY)
    abstract val sharedAssets: ConfigurableFileCollection

    @get:OutputDirectory
    abstract val output: DirectoryProperty

    @get:Inject
    abstract val files: FileSystemOperations

    @TaskAction
    fun copyAssets() {
        check(sharedAssets.files.all { it.isFile })
        files.sync { from(sharedAssets); into(output) }
    }
}

androidComponents.onVariants { variant ->
    val copy = tasks.register<CopySharedAssets>("copy${variant.name.replaceFirstChar { it.uppercase() }}SharedAssets") {
        sharedAssets.from(rootProject.file("../LICENSE"),
            rootProject.file("../ios/Resources/native-bridge.js"),
            rootProject.file("../ios/Resources/native-storage.js"))
    }
    variant.sources.assets?.addGeneratedSourceDirectory(copy, CopySharedAssets::output)
}

dependencies {
    implementation("androidx.activity:activity:1.13.1")
    implementation("androidx.core:core-ktx:1.20.0")
    implementation("androidx.webkit:webkit:1.18.0")
    implementation("com.squareup.okhttp3:okhttp:5.5.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")
    implementation("com.google.zxing:core:3.6.0")
    implementation("org.msgpack:msgpack-core:0.9.15")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20261213")
}
