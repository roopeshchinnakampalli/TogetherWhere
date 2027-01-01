import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
}

// Your own values live in android/local.properties, which is never committed.
val localProps = Properties().apply {
    val file = rootProject.file("local.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
fun value(key: String): String = (localProps.getProperty(key) ?: System.getenv(key) ?: "").trim()
fun setting(key: String): String = "\"${value(key)}\""

android {
    namespace = "com.roopesh.togetherwhere"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.roopesh.togetherwhere"
        minSdk = 28
        targetSdk = 36
        versionCode = 2
        versionName = "1.1.0"

        buildConfigField("String", "SUPABASE_URL", setting("SUPABASE_URL"))
        buildConfigField("String", "SUPABASE_KEY", setting("SUPABASE_KEY"))
        buildConfigField("String", "GOOGLE_WEB_CLIENT_ID", setting("GOOGLE_WEB_CLIENT_ID"))
        // Without a key the app shows its own drawn map everywhere
        buildConfigField("boolean", "HAS_GOOGLE_MAPS", "${value("GOOGLE_MAPS_KEY").isNotEmpty()}")
        manifestPlaceholders["googleMapsKey"] = value("GOOGLE_MAPS_KEY")
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
        // ./gradlew testDebugUnitTest -Ppictures=trips,trip draws those screens into build/pictures
        unitTests.all {
            it.systemProperty("pictures", providers.gradleProperty("pictures").getOrElse(""))
            it.systemProperty("roborazzi.test.record", "true")
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.navigation.compose)

    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.material3)
    implementation(libs.compose.material.icons)

    implementation(libs.credentials)
    implementation(libs.credentials.play.services)
    implementation(libs.googleid)

    implementation(platform(libs.supabase.bom))
    implementation(libs.supabase.auth)
    implementation(libs.supabase.postgrest)
    implementation(libs.supabase.functions)
    implementation(libs.ktor.okhttp)
    implementation(libs.serialization.json)
    implementation(libs.age.signals)
    implementation(libs.maplibre)

    implementation(libs.google.maps)
    implementation(libs.glance)

    testImplementation(libs.junit)
    // Pictures of the screens on a computer, without an emulator
    testImplementation(platform(libs.compose.bom))
    testImplementation(libs.robolectric)
    testImplementation(libs.roborazzi)
    testImplementation(libs.roborazzi.compose)
    testImplementation(libs.compose.ui.test)
    debugImplementation(libs.compose.ui.test.manifest)
}
