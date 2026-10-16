# Creare e installare l'app Android sul proprio telefono

Questa guida parte dal progetto sul tuo Mac e arriva a un'app installata sul telefono. Per iniziare usa il percorso APK debug: funziona con la configurazione attuale e non richiede un account Google Play. Per un uso continuativo puoi poi preparare una release firmata con una tua chiave.

L'app parte in modalità locale anonima. Puoi importare PDF, EPUB e TXT, leggere e annotare senza pubblicare Laravel, PostgreSQL o il sito web. Scaricare un articolo da un link richiede Internet verso il sito di origine. Le funzioni cloud richiedono invece un backend raggiungibile e una sottoscrizione attiva separata.

Un APK si installa su Android; per un iPhone serve una build iOS con strumenti e firma Apple.

## 1. Preparare il Mac

Apri Terminale ed esegui:

```sh
cd /Users/giuseppevignanello/reading-workspace/apps/mobile
flutter doctor -v
flutter doctor --android-licenses
flutter pub get
```

Accetta le licenze quando richiesto. In Android Studio, SDK Manager deve avere Android SDK Platform 37 e, nella scheda SDK Tools, Android SDK Platform-Tools, Android SDK Build-Tools e Android SDK Command-line Tools. Gradle può scaricare ulteriori componenti durante la compilazione.

Il progetto usa `compileSdk = 37`, AGP 9.1.1 e Gradle 9.3.1. SDK 37 è necessario per compilare il plugin di condivisione; non significa che il telefono debba avere Android 17. La versione minima installabile è quella risolta da `flutter.minSdkVersion` e dai requisiti dei plugin.

## 2. Collegare il telefono via USB

1. Sul telefono apri Impostazioni → Informazioni sul telefono e tocca sette volte Numero build. Su alcuni produttori Numero build è dentro Informazioni software.
2. Apri le nuove Opzioni sviluppatore e abilita Debug USB.
3. Collega il telefono al Mac con un cavo che supporti il trasferimento dati; sblocca lo schermo.
4. Sul telefono autorizza il computer quando compare la richiesta per il debug USB.
5. Nel Terminale esegui `flutter devices`. Copia l'ID del telefono fisico, distinto da `emulator-5554`.

Puoi anche controllare la connessione con ADB. Questo è il percorso predefinito dell'SDK sul tuo Mac; se SDK Manager ne mostra un altro, usa quello:

```sh
"$HOME/Library/Android/sdk/platform-tools/adb" devices
```

Lo stato deve essere `device`. `unauthorized` significa che devi autorizzare la connessione sul telefono; `offline` richiede di controllare cavo, connessione e stato del dispositivo.

## 3. Percorso rapido: creare l'APK debug

Questo APK usa la chiave debug generata dagli strumenti Android. È adatto alle tue prove personali e contiene gli strumenti di debug; per la distribuzione usa una release firmata.

```sh
cd /Users/giuseppevignanello/reading-workspace/apps/mobile
flutter build apk --debug
open build/app/outputs/flutter-apk
```

Il file da installare è:

```text
/Users/giuseppevignanello/reading-workspace/apps/mobile/build/app/outputs/flutter-apk/app-debug.apk
```

### Installazione via USB

Nel comando seguente sostituisci `ID_TELEFONO` con l'ID ottenuto al punto 2; non inserire letteralmente quel testo:

```sh
"$HOME/Library/Android/sdk/platform-tools/adb" -s ID_TELEFONO install -r build/app/outputs/flutter-apk/app-debug.apk
```

Attendi `Success`, poi cerca **Reading Workspace** tra le app del telefono. Puoi scollegare il cavo e chiudere il Terminale: l'app rimane installata e funziona autonomamente. `-r` richiede l'installazione come aggiornamento conservando i dati dell'app, purché firma e pacchetto siano compatibili.

Se vuoi sviluppare direttamente sul telefono, puoi usare invece `flutter run -d ID_TELEFONO`: compila, installa e avvia l'app con il debug collegato.

### Installazione trasferendo il file APK

Puoi trasferire `app-debug.apk` al telefono con un servizio o un metodo di trasferimento file a tua scelta. Aprilo dall'app File/Download del telefono e autorizza, se richiesto, l'installazione da quella specifica app. Le voci delle impostazioni variano per produttore e versione Android. Non serve abilitare il debug USB per questo metodo.

Se il sistema o le regole di un dispositivo aziendale bloccano l'installazione, segui il messaggio mostrato sul telefono. Il percorso USB è utile anche per ottenere un errore preciso con ADB.

## 4. Release firmata per un uso continuativo

Attualmente `android/app/build.gradle.kts` imposta `signingConfig = null` per le release. Prima di produrre un APK release installabile devi configurare la firma. I passaggi seguenti descrivono una modifica da applicare: questa guida non ha già configurato o creato una chiave.

### Creare una chiave personale una sola volta

Conserva chiave e password: serviranno per tutti gli aggiornamenti della stessa installazione. Crea il file fuori dal repository:

```sh
mkdir -p "$HOME/.android"
keytool -genkeypair -v \
  -keystore "$HOME/.android/reading-workspace-release.jks" \
  -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 \
  -alias reading-workspace
```

Il comando chiede password e informazioni del certificato. Per semplicità puoi usare la stessa password per chiave e archivio. Non rigenerare la chiave per ogni build e conservane una copia privata insieme alle credenziali.

Se `keytool` non viene trovato, esegui `flutter doctor -v`: accanto a `Java binary at` trovi il percorso di `java`. Usa il programma `keytool` nella stessa cartella, racchiudendo il percorso tra virgolette se contiene spazi.

### Creare il file locale delle credenziali

Crea `apps/mobile/android/key.properties` con questo contenuto, sostituendo le password con quelle scelte:

```properties
storePassword=PASSWORD_ARCHIVIO
keyPassword=PASSWORD_CHIAVE
keyAlias=reading-workspace
storeFile=/Users/giuseppevignanello/.android/reading-workspace-release.jks
```

Usa il percorso assoluto in `storeFile`: qui `~` non viene espanso come nel Terminale. Per password con caratteri speciali rispetta l'escaping del formato Java Properties. Il file `android/.gitignore` esclude già `key.properties`, `*.jks` e `*.keystore`; non forzare la loro aggiunta a Git.

### Collegare la firma alla configurazione Gradle

In `apps/mobile/android/app/build.gradle.kts`, dopo il blocco `plugins { ... }` e prima di `android { ... }`, aggiungi:

```kotlin
val signingProperties = java.util.Properties()
val signingPropertiesFile = rootProject.file("key.properties")
if (signingPropertiesFile.exists()) {
    signingPropertiesFile.inputStream().use { signingProperties.load(it) }
}
```

Dentro `android { ... }`, prima di `buildTypes`, aggiungi:

```kotlin
signingConfigs {
    if (signingPropertiesFile.exists()) {
        create("personalRelease") {
            keyAlias = signingProperties.getProperty("keyAlias")
            keyPassword = signingProperties.getProperty("keyPassword")
            storeFile = file(signingProperties.getProperty("storeFile"))
            storePassword = signingProperties.getProperty("storePassword")
        }
    }
}
```

Nel blocco `buildTypes { release { ... } }`, sostituisci `signingConfig = null` con:

```kotlin
signingConfig = signingConfigs.findByName("personalRelease")
```

Elimina i vecchi commenti che parlano di firma debug della release: non descrivono questa configurazione. Il caricamento condizionale permette di continuare a compilare in debug sui computer senza chiave; una release installabile richiede comunque il file e la chiave corretti.

### Compilare e installare la release

```sh
cd /Users/giuseppevignanello/reading-workspace/apps/mobile
flutter clean
flutter pub get
flutter build apk --release --build-name=1.0.0 --build-number=1
```

Il risultato è `build/app/outputs/flutter-apk/app-release.apk`. Questo APK universale è più grande ma evita di scegliere l'architettura del telefono. Installalo via USB:

```sh
"$HOME/Library/Android/sdk/platform-tools/adb" -s ID_TELEFONO install -r build/app/outputs/flutter-apk/app-release.apk
```

Puoi anche trasferire il file e aprirlo dal telefono, come per l'APK debug. Se hai già installato una build debug sullo stesso telefono, leggi prima il punto 5: la firma release è diversa.

## 5. Aggiornare l'app e conservare i dati

Per gli aggiornamenti mantieni lo stesso `applicationId` (`com.readingworkspace.mobile`) e la stessa chiave di firma. Aumenta il numero di build, per esempio:

```sh
flutter build apk --release --build-name=1.0.1 --build-number=2
"$HOME/Library/Android/sdk/platform-tools/adb" -s ID_TELEFONO install -r build/app/outputs/flutter-apk/app-release.apk
```

Per aggiornare una build debug, ricompila con `flutter build apk --debug` e reinstalla il relativo APK con `install -r`, usando lo stesso ambiente e la stessa chiave debug. Se cambi Mac, la chiave debug può essere diversa.

Prima di aggiornamenti importanti, usa nell'app **Settings → Export local data and original files** e conserva lo ZIP fuori dallo spazio dell'app. L'export contiene dati e originali, ma la UI per ripristinare automaticamente lo ZIP non è implementata.

Non disinstallare l'app e non usare Cancella dati per risolvere un errore di firma: elimineresti la libreria locale, i file e le annotazioni. I backup Android dell'app sono disabilitati. Un'installazione nell'emulatore e una sul telefono hanno dati separati; installare lo stesso APK non trasferisce la libreria.

`INSTALL_FAILED_UPDATE_INCOMPATIBLE` indica di solito che l'app installata ha una firma diversa, per esempio passando da debug a release. Android non consente di sostituirla direttamente conservando i dati con la normale installazione. Prima di fare questo passaggio, esporta e pianifica il recupero dei contenuti; il progetto non offre ancora un ripristino ZIP automatico. Per le prime prove conviene scegliere subito quale tipo di firma continuare a usare.

## 6. Controllare l'installazione sul telefono

Dopo l'installazione apri Reading Workspace, importa un piccolo TXT o PDF e verifica lettura, annotazioni e riapertura dopo aver chiuso l'app. Prova la lettura dei contenuti già importati anche senza rete, poi verifica l'export. Per i link serve invece una connessione al sito di origine. Questi sono controlli da eseguire sul tuo dispositivo; la guida non certifica che siano già stati superati.

## 7. Quando servirà un vero deploy cloud

Per l'uso locale non serve un server. Se vuoi web, sincronizzazione, contenuti cloud o AI, segui [Deployment e backup](deployment.md), [Setup](setup.md) e [Sottoscrizioni](features/subscriptions.md). Configura un dominio HTTPS raggiungibile dal telefono, Laravel, database, storage e worker, oltre ai servizi di abbonamento richiesti.

Solo dopo quella configurazione, compila la release con l'endpoint reale, ad esempio `--dart-define=API_BASE_URL=https://TUO_DOMINIO/api/v1`. Il dominio è un segnaposto. `10.0.2.2` è dedicato all'emulatore; `127.0.0.1` sul telefono indica il telefono stesso. Un account da solo non abilita le funzioni cloud: serve una sottoscrizione attiva. Non inserire chiavi private o credenziali server nei parametri della build mobile.

La pubblicazione su Google Play è un percorso successivo: richiede firma, configurazione dello store e controlli di rilascio. Un file AAB (`flutter build appbundle --release`, dopo aver configurato la firma) serve alla distribuzione tramite store e non si apre sul telefono come un APK.

## Problemi frequenti

| Messaggio o comportamento | Cosa controllare |
| --- | --- |
| `flutter: command not found` | SDK Flutter e PATH; vedi [Setup](setup.md). |
| Il telefono non compare | Cavo dati, schermo sbloccato, Debug USB e autorizzazione sul telefono. |
| Compare solo l'emulatore | Usa `adb devices` e seleziona l'ID del telefono fisico con `-s`. |
| Errore relativo ad Android SDK 37 | Installa Platform 37; mantieni `compileSdk = 37` e AGP 9.1.1 o una combinazione compatibile. |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | Firma diversa: consulta il punto 5 prima di rimuovere qualsiasi dato. |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | Usa un numero di build superiore a quello già installato. |
| `INSTALL_PARSE_FAILED_NO_CERTIFICATES` | L'APK non ha una firma valida: completa il punto 4 o usa l'APK debug. |
| App installata, cloud non raggiungibile | Per la release serve un endpoint HTTPS e una sottoscrizione attiva; la modalità locale funziona autonomamente. |

## Riferimenti e stato della guida

Guida verificata rispetto ai file di configurazione del repository e alle istruzioni ufficiali disponibili il 15 ottobre 2026. Non sono stati generati chiavi o APK né eseguita un'installazione su telefono durante la stesura. La compatibilità effettiva con il tuo dispositivo e l'accettazione dei servizi store richiedono verifiche dedicate.

- [Flutter: build e rilascio Android](https://docs.flutter.dev/deployment/android)
- [Android: ADB, dispositivi e installazione APK](https://developer.android.com/tools/adb)
- [Android: firma delle app e aggiornamenti](https://developer.android.com/studio/publish/app-signing)
- [Comportamento e limiti dei dati locali](features/local-first.md)
