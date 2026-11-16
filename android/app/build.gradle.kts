plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.tenga.kibare"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // Identifiant unique et definitive de l'application.
        // NE PLUS CHANGER apres le premier deploiement sur les tablettes :
        // changer l'id = application differente = desinstallation/reinstallation
        // obligatoire (perte des donnees locales + re-provisionnement kiosque).
        applicationId = "com.tenga.kibare"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            // Keystore de production. NE JAMAIS PERDRE ce fichier ni ses
            // mots de passe : sans lui, aucune mise a jour de l'application
            // ne pourra etre installee par-dessus l'existante sur les
            // tablettes (voir README_DOC.md, section Signature).
            keyAlias = System.getenv("TENGA_KEY_ALIAS") ?: "tenga-upload"
            // Chemin par defaut : keystore a la racine du projet Flutter.
            // (Relatif au dossier android/app.)
            storeFile = file(System.getenv("TENGA_KEYSTORE_PATH") ?: "../../tenga-release.keystore")
            storePassword = System.getenv("TENGA_KEYSTORE_PASSWORD") ?: "TengaKibare2026!"
            keyPassword = System.getenv("TENGA_KEY_PASSWORD") ?: "TengaKibare2026!"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

flutter {
    source = "../.."
}
