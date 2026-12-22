// :diorama-core — product-neutral 2.5D layered scene engine.
//
// Knows nothing about Tiko, countries, geography or children. It answers one
// class of question: given a scene of depth-sorted layers and a camera, where
// does everything belong, what did the user touch, and how does the camera
// move. Rendering belongs to whoever consumes it.
//
// No framework target of its own: it is exported through :tikokotlinkit's
// TikoCore.xcframework, because Kotlin/Native embeds its runtime per framework.
//
// The jvm target exists so the engine's test suite runs on Linux CI without a
// Mac.

plugins {
    alias(libs.plugins.kotlinMultiplatform)
    alias(libs.plugins.kotlinSerialization)
}

kotlin {
    explicitApi()

    jvm()
    iosArm64()
    iosSimulatorArm64()
    iosX64()

    sourceSets {
        commonMain.dependencies {
            implementation(libs.kotlinx.serialization.json)
        }
        commonTest.dependencies {
            implementation(kotlin("test"))
        }
    }
}
