import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
}

// 릴리스 서명 정보는 저장소에 넣지 않는다. apps/android/keystore.properties (gitignore) 에서 읽는다.
// 파일이 없으면 릴리스 빌드는 서명 없이 만들어진다. 만드는 법은 docs/RELEASE.md 를 본다.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("keystore.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "com.parkjeongseop.hwp"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.parkjeongseop.hwp"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1.0.0"
    }

    signingConfigs {
        if (keystoreProperties.containsKey("storeFile")) {
            create("release") {
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
            // R8 로 쓰지 않는 코드와 자원을 덜어 낸다. 난독화 대응표(mapping.txt)는 AAB 에 함께 들어가
            // Play 가 비정상 종료 기록을 원래 이름으로 풀어 보여 준다.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    androidResources {
        // 이미 압축된 웹 자원은 APK 안에서 다시 압축하지 않는다(WebView 로딩이 빨라진다).
        noCompress += listOf("wasm", "woff2", "png")
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.appcompat)
    implementation(libs.androidx.activity.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.webkit)
    implementation(libs.androidx.recyclerview)
    implementation(libs.kotlinx.coroutines.android)
    testImplementation(libs.junit)
}
