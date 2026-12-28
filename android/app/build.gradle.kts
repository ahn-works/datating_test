import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val uploadProperties = Properties()
val uploadFile = rootProject.file("key.properties")
if (uploadFile.isFile) uploadFile.inputStream().use { uploadProperties.load(it) }
val firebaseConfig = file("google-services.json")
if (firebaseConfig.isFile) apply(plugin = "com.google.gms.google-services")

// google-services.json 이 없으면 시험용(debug) 앱에서 Firebase 가 켜지지 않아 로그인도 목록도 안 된다(#176).
// 그때만 웹과 같은 공개 설정을 debug 앱에 넣는다. 값은 lib/main.dart 한 곳에만 두고 여기서 읽는다.
// 스토어용(release)은 아래 preReleaseBuild 검사대로 google-services.json 이 있어야만 만들어진다.
fun webFirebaseOption(name: String): String {
    val main = rootProject.file("../lib/main.dart").readText()
    val found = Regex("""\b$name:\s*"([^"]+)"""").find(main)
    return checkNotNull(found) { "lib/main.dart 의 FirebaseOptions 에서 $name 을 찾지 못했다" }.groupValues[1]
}

android {
    namespace = "com.codenmood.oomu"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.codenmood.oomu"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        multiDexEnabled = true
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (uploadFile.isFile) create("upload") {
            storeFile = rootProject.file(uploadProperties.getProperty("storeFile"))
            storePassword = uploadProperties.getProperty("storePassword")
            keyAlias = uploadProperties.getProperty("keyAlias")
            keyPassword = uploadProperties.getProperty("keyPassword")
        }
    }

    buildFeatures {
        resValues = true
    }

    buildTypes {
        debug {
            if (!firebaseConfig.isFile) {
                resValue("string", "google_app_id", webFirebaseOption("appId"))
                resValue("string", "google_api_key", webFirebaseOption("apiKey"))
                resValue("string", "project_id", webFirebaseOption("projectId"))
                resValue("string", "gcm_defaultSenderId", webFirebaseOption("messagingSenderId"))
                resValue("string", "google_storage_bucket", webFirebaseOption("storageBucket"))
            }
        }
        release {
            signingConfig = signingConfigs.findByName("upload")
        }
    }
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        check(uploadFile.isFile) { "Missing android/key.properties for Play upload signing" }
        check(firebaseConfig.isFile) { "Missing android/app/google-services.json for the OOMU Android app" }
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
