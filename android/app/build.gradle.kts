plugins {
    id("com.android.application") version "8.11.1"
    id("org.jetbrains.kotlin.android") version "2.2.21"
}

android {
    namespace = "ru.pixdev.labid"
    compileSdk = 36
    defaultConfig {
        applicationId = "ru.pixdev.labid"
        minSdk = 30
        targetSdk = 36
        versionCode = providers.gradleProperty("versionCode").orNull?.toInt() ?: 13
        versionName = providers.gradleProperty("versionName").orNull ?: "1.3.0"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
kotlin { jvmToolchain(21); compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }

// Keep a single copy of the message contract and the storage allowlist on both platforms.
val bridgeAssets by tasks.registering(Sync::class) {
    from(rootProject.file("../ios/Resources")) {
        include("native-bridge.js", "native-storage.js")
    }
    into(layout.buildDirectory.dir("generated/bridge"))
}
android.sourceSets["main"].assets.srcDir(bridgeAssets)
tasks.named("preBuild").configure { dependsOn(bridgeAssets) }

dependencies {
    implementation("androidx.activity:activity:1.11.0")
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.webkit:webkit:1.16.0")
    implementation("com.squareup.okhttp3:okhttp:5.3.2")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")
    implementation("com.google.zxing:core:3.5.4")
    implementation("org.msgpack:msgpack-core:0.9.15")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20261213")
}
