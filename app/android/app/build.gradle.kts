import groovy.json.JsonSlurper
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 업로드 키 (android/key.properties, android/app/upload-keystore.jks). 둘 다 git 제외, 따로 백업할 것
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// 광고와 랭킹 ID도 같은 파일(android/key.properties, git 제외)에서 읽는다.
//   admobAppId=ca-app-pub-xxxxxxxxxxxxxxxx~yyyyyyyyyy   (AdMob 앱 ID)
//   pgsAppId=123456789012                              (Play 게임즈 서비스 앱 ID, 숫자)
// 없으면 개발용 값: 구글 공식 테스트 AdMob 앱 ID와 가짜 Play 게임즈 ID(랭킹은 꺼짐).
val admobAppId = (keystoreProperties["admobAppId"] as String?) ?: "ca-app-pub-3940256099942544~3347511713"
val pgsAppId = (keystoreProperties["pgsAppId"] as String?) ?: "0"

// 사용 기록을 보낼 Firebase 앱 (app/env/google-services.json, git 제외). 없으면 사용 기록만 동작하지 않는다.
// 값 세 개만 필요해서 google-services 플러그인 없이 문자열 리소스로 넣는다.
val firebaseConfigFile = rootProject.file("../env/google-services.json")
val firebaseStrings: Map<String, String> = if (firebaseConfigFile.exists()) {
    val json = JsonSlurper().parse(firebaseConfigFile, "UTF-8") as Map<*, *>
    val project = json["project_info"] as Map<*, *>
    val client = (json["client"] as List<*>).first() as Map<*, *>
    mapOf(
        "google_app_id" to (client["client_info"] as Map<*, *>)["mobilesdk_app_id"] as String,
        "google_api_key" to ((client["api_key"] as List<*>).first() as Map<*, *>)["current_key"] as String,
        "project_id" to project["project_id"] as String,
    )
} else {
    emptyMap()
}

android {
    namespace = "com.chosunglove.chosungquiz"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        resValues = true // pgs_app_id 문자열 리소스를 만들기 위해 필요
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true // flutter_local_notifications가 요구
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.chosunglove.chosungquiz"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // google_mobile_ads가 24 이상을 요구
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        manifestPlaceholders["admobAppId"] = admobAppId
        // 숫자만 있는 값은 안드로이드가 정수로 읽어서 SDK가 못 읽는다. 문자열 리소스로 넣어야 한다
        resValue("string", "pgs_app_id", pgsAppId)
        firebaseStrings.forEach { (name, value) -> resValue("string", name, value) }
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = (keystoreProperties["storeFile"] as String?)?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            // 축소(R8) 보존 규칙. 리플렉션으로 만드는 클래스가 지워져 시작하자마자 죽는 문제 방지
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // key.properties가 없는 환경(다른 PC 등)에서는 디버그 키로 서명해 빌드만 되게 함. 스토어 업로드용은 반드시 업로드 키
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
