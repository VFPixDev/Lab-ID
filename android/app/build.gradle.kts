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
        versionCode = providers.gradleProperty("versionCode").orNull?.toInt() ?: 29
        versionName = providers.gradleProperty("versionName").orNull ?: "1.3.4"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
kotlin { jvmToolchain(21); compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }

// Keep a single copy of the message contract and the storage allowlist on both platforms.
abstract class CopyBridgeAssets : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.NAME_ONLY)
    abstract val scripts: ConfigurableFileCollection

    @get:OutputDirectory
    abstract val output: DirectoryProperty

    @get:Inject
    abstract val files: FileSystemOperations

    @TaskAction
    fun copyScripts() {
        check(scripts.files.all { it.isFile })
        files.sync { from(scripts); into(output) }
    }
}

androidComponents.onVariants { variant ->
    val copy = tasks.register<CopyBridgeAssets>("copy${variant.name.replaceFirstChar { it.uppercase() }}Bridge") {
        scripts.from(rootProject.file("../ios/Resources/native-bridge.js"),
            rootProject.file("../ios/Resources/native-storage.js"))
    }
    variant.sources.assets?.addGeneratedSourceDirectory(copy, CopyBridgeAssets::output)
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
