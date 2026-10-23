import 'dart:ui';

/// New audio copy is EN/ES/IT; speech locale can be selected independently.
class SpeechCopy {
  final String language;
  SpeechCopy([String? locale])
    : language = (locale ?? PlatformDispatcher.instance.locale.languageCode)
          .split(RegExp('[-_]'))
          .first;
  String text(String key) =>
      (_messages[language] ?? _messages['en']!)[key] ??
      _messages['en']![key] ??
      key;
  static const _messages = {
    'en': {
      'playback_service': 'The speech service could not process the request. Try again or check system speech settings.',
      'playback_voice_rejected': 'The engine could not activate an installed voice for this language. Refresh voices or check system speech settings.',
      'playback_assets': 'The speech engine reports that voice data is not ready. Check the voice download in system speech settings.',
      'playback_output':
          'Audio output failed. Check the speaker or headphones and try again.',
      'playback_audio_focus': 'Audio is currently unavailable to the reader. Stop other audio and try again.',
      'playback_synthesis': 'The engine could not read this passage with the installed offline voices. Try another voice or check system speech settings.',
      'playback_failed': 'Reading stopped or could not start. Try another voice or check system speech settings.',
      'audio_language': 'Audio language · all reading and notes',
      'auto_language': 'Auto · detect language',
      'audio_language_hint': 'Applies throughout the app. Reading voices and dictation packs are installed separately. Auto dictation depends on device support.',
      'detected_language': 'Detected language',
      'auto_unavailable': 'Could not detect the text language locally. Choose an installed language below.',
      'auto_dictation_unavailable': 'Automatic dictation language is unavailable on this device. Choose an installed language in Audio language.',
      'dictation_settings': 'System dictation settings',
      'accept': 'Accept',
      'local_recognizer_missing': 'This device does not expose an on-device speech recognizer to apps. Installed reading voices are separate from dictation. You can still type a note.',
      'text_note': 'Text note',
      'speak_note': 'Speak note',
      'close_note_actions': 'Close note actions',
      'save_note': 'Save note',
      'saving': 'Saving…',
      'saved_note': 'Note saved. You can edit it in your notes.',
      'speech_only_privacy': 'Recognition stays on this device and recordings are not saved. Review the text, then accept to save your note.',
      'speech_only_transcript': 'Recognized note text',
      'voice_prompt': 'Tap Start dictation and speak.',
      'global_language_hint': 'Global audio language',
      'voice_note_failed': 'Could not save this note. Your transcription is kept here; try again or discard.',

      'dictation_language': 'Dictation language · all notes',
      'preferences_unsaved':
          'Language changed for this session, but could not be saved.',
      'speech_settings': 'System speech settings',
      'assets': 'The recognizer reported that this language is unavailable offline. Its inventory may be incomplete; check system dictation settings or choose the language manually.',
      'permission': 'Microphone permission was denied. Enable it in app settings to dictate. You can still type your note.',
      'unsupported_locale': 'The on-device recognizer does not support this language. You can still type your note.',
      'no_speech': 'No speech was recognized. Check the microphone and try again, or type your note.',
      'recognizer_busy': 'The microphone or recognizer is busy. Stop other recording apps and try again.',
      'audio_error': 'The microphone could not start. Check microphone access and try again.',

      'listen': 'Listen offline',
      'voice': 'Installed offline voice',
      'language': 'Speech language',
      'play': 'Play',
      'pause': 'Pause',
      'resume': 'Resume',
      'stop': 'Stop',
      'previous': 'Previous sentence',
      'next': 'Next sentence',
      'follow': 'Follow passage',
      'speed': 'Speed',
      'sleep': 'Sleep timer',
      'off': 'Off',
      'minutes': 'minutes',
      'close': 'Close player',
      'loading': 'Checking installed voices…',
      'unavailable': 'The speech engine did not expose an offline voice for this language. Check detected voices to see what each engine reports.',
      'empty': 'No readable extracted text. Original files are preserved.',
      'retry': 'Try again',
      'dictate': 'Dictate note',
      'privacy': 'Recognition stays on this device. Recordings are not saved. Only text you confirm enters the editor; save your note separately.',
      'start': 'Start dictation',
      'finish': 'Finish dictation',
      'insert': 'Insert text',
      'discard': 'Discard',
      'typed': 'On-device recognition is unavailable for this language or microphone access was denied. You can still type your note.',
      'transcript': 'Review and edit transcript',
      'recording': 'Listening…',
      'finalizing': 'Finishing…',
      'failed':
          'Speech stopped or is unavailable. You can keep editing your text.',
      'position': 'Listening position could not be saved.',
      'manual_language': 'Choose another language',
      'manual_language_hint': 'Use a language even if the system inventory omits it. This choice does not confirm that an offline voice or dictation model is installed.',
      'language_tag': 'Language code',
      'speech_diagnostics': 'Check detected voices',
      'diagnostics_unavailable':
          'Voice details are unavailable on this device.',
    },
    'es': {
      'playback_service': 'El servicio de voz no pudo procesar la solicitud. Reintenta o revisa los ajustes de voz del sistema.',
      'playback_voice_rejected': 'El motor no pudo activar una voz instalada para este idioma. Actualiza las voces o revisa los ajustes de voz del sistema.',
      'playback_assets': 'El motor indica que los datos de voz no están listos. Comprueba la descarga en los ajustes de voz del sistema.',
      'playback_output': 'La salida de audio falló. Comprueba el altavoz o los auriculares y reintenta.',
      'playback_audio_focus': 'El audio no está disponible para el lector. Detén otras reproducciones y reintenta.',
      'playback_synthesis': 'El motor no pudo leer este pasaje con las voces instaladas sin conexión. Prueba otra voz o revisa los ajustes de voz del sistema.',
      'playback_failed': 'La lectura se detuvo o no pudo comenzar. Prueba otra voz o revisa los ajustes de voz del sistema.',
      'audio_language': 'Idioma de audio · lecturas y notas',
      'auto_language': 'Auto · detectar idioma',
      'audio_language_hint': 'Se aplica a toda la app. Las voces de lectura y los paquetes de dictado se instalan por separado. El dictado automático depende del dispositivo.',
      'detected_language': 'Idioma detectado',
      'auto_unavailable': 'No se pudo detectar el idioma localmente. Elige un idioma instalado.',
      'auto_dictation_unavailable': 'El dictado automático no está disponible en este dispositivo. Elige un idioma instalado en Idioma de audio.',
      'dictation_settings': 'Ajustes de dictado del sistema',
      'accept': 'Aceptar',
      'local_recognizer_missing': 'Este dispositivo no ofrece reconocimiento de voz local a las apps. Las voces de lectura son independientes del dictado. Puedes escribir una nota.',
      'text_note': 'Nota de texto',
      'speak_note': 'Dictar nota',
      'close_note_actions': 'Cerrar opciones de nota',
      'save_note': 'Guardar nota',
      'saving': 'Guardando…',
      'saved_note': 'Nota guardada. Puedes editarla en tus notas.',
      'speech_only_privacy': 'El reconocimiento es local y no se guardan grabaciones. Revisa el texto y acepta para guardar la nota.',
      'speech_only_transcript': 'Texto reconocido de la nota',
      'voice_prompt': 'Pulsa Iniciar dictado y habla.',
      'global_language_hint': 'Idioma configurado en Ajustes',
      'voice_note_failed': 'No se pudo guardar la nota. La transcripción se conserva aquí; reintenta o descártala.',

      'dictation_language': 'Idioma de dictado · todas las notas',
      'preferences_unsaved':
          'El idioma cambió para esta sesión, pero no se pudo guardar.',
      'speech_settings': 'Ajustes de voz del sistema',
      'assets': 'El reconocedor indica que este idioma no está disponible sin conexión. Su inventario puede estar incompleto; revisa los ajustes de dictado o elige el idioma manualmente.',
      'permission': 'Se denegó el micrófono. Actívalo en los ajustes de la app para dictar. Puedes escribir la nota.',
      'unsupported_locale': 'El reconocedor local no admite este idioma. Puedes escribir la nota.',
      'no_speech': 'No se reconoció voz. Comprueba el micrófono y reintenta o escribe la nota.',
      'recognizer_busy': 'El micrófono o reconocedor está ocupado. Cierra otras apps de grabación y reintenta.',
      'audio_error': 'No se pudo iniciar el micrófono. Comprueba los permisos y reintenta.',

      'listen': 'Escuchar sin conexión',
      'voice': 'Voz instalada sin conexión',
      'language': 'Idioma de voz',
      'play': 'Reproducir',
      'pause': 'Pausar',
      'resume': 'Continuar',
      'stop': 'Detener',
      'previous': 'Frase anterior',
      'next': 'Frase siguiente',
      'follow': 'Seguir el pasaje',
      'speed': 'Velocidad',
      'sleep': 'Temporizador',
      'off': 'Desactivado',
      'minutes': 'minutos',
      'close': 'Cerrar reproductor',
      'loading': 'Buscando voces instaladas…',
      'unavailable': 'El motor no ha indicado ninguna voz sin conexión para este idioma. Comprueba las voces detectadas de cada motor.',
      'empty': 'No hay texto extraído legible. Se conservan los archivos originales.',
      'retry': 'Reintentar',
      'dictate': 'Dictar nota',
      'privacy': 'El reconocimiento se realiza en este dispositivo. No se guardan grabaciones. Solo el texto que confirmes se inserta en el editor; guarda la nota por separado.',
      'start': 'Iniciar dictado',
      'finish': 'Finalizar dictado',
      'insert': 'Insertar texto',
      'discard': 'Descartar',
      'typed': 'El reconocimiento local no está disponible para este idioma o se denegó el micrófono. Puedes escribir la nota.',
      'transcript': 'Revisar y editar transcripción',
      'recording': 'Escuchando…',
      'finalizing': 'Finalizando…',
      'failed': 'La voz se detuvo o no está disponible. Puedes seguir editando el texto.',
      'position': 'No se pudo guardar la posición de escucha.',
      'manual_language': 'Elegir otro idioma',
      'manual_language_hint': 'Usa un idioma aunque el inventario del sistema lo omita. Esta selección no confirma que su voz o modelo de dictado esté instalado.',
      'language_tag': 'Código de idioma',
      'speech_diagnostics': 'Comprobar voces detectadas',
      'diagnostics_unavailable':
          'Los detalles de las voces no están disponibles en este dispositivo.',
    },
    'it': {
      'playback_service': 'Il servizio vocale non ha elaborato la richiesta. Riprova o controlla le impostazioni vocali di sistema.',
      'playback_voice_rejected': 'Il motore non riesce ad attivare una voce installata per questa lingua. Aggiorna le voci o controlla le impostazioni vocali di sistema.',
      'playback_assets': 'Il motore segnala che i dati della voce non sono pronti. Controlla il download nelle impostazioni vocali di sistema.',
      'playback_output': 'Uscita audio non disponibile. Controlla altoparlante o cuffie e riprova.',
      'playback_audio_focus': 'L’audio non è disponibile per il lettore. Interrompi le altre riproduzioni e riprova.',
      'playback_synthesis': 'Il motore non riesce a leggere questo passaggio con le voci offline installate. Prova un’altra voce o controlla le impostazioni vocali di sistema.',
      'playback_failed': 'La lettura si è interrotta o non è partita. Prova un’altra voce o controlla le impostazioni vocali di sistema.',
      'audio_language': 'Lingua audio · letture e note',
      'auto_language': 'Auto · rileva lingua',
      'audio_language_hint': 'Si applica a tutta l’app. Le voci di lettura e i pacchetti di dettatura si installano separatamente. La dettatura automatica dipende dal dispositivo.',
      'detected_language': 'Lingua rilevata',
      'auto_unavailable': 'Impossibile rilevare la lingua localmente. Scegli una lingua installata.',
      'auto_dictation_unavailable': 'La lingua automatica di dettatura non è disponibile su questo dispositivo. Scegli una lingua installata in Lingua audio.',
      'dictation_settings': 'Impostazioni di dettatura del sistema',
      'accept': 'Accetta',
      'local_recognizer_missing': 'Questo dispositivo non offre alle app un riconoscimento vocale locale. Le voci di lettura sono separate dalla dettatura. Puoi scrivere una nota.',
      'text_note': 'Nota di testo',
      'speak_note': 'Detta nota',
      'close_note_actions': 'Chiudi opzioni nota',
      'save_note': 'Salva nota',
      'saving': 'Salvataggio…',
      'saved_note': 'Nota salvata. Puoi modificarla nelle tue note.',
      'speech_only_privacy': 'Il riconoscimento avviene sul dispositivo e le registrazioni non vengono salvate. Rivedi il testo e accetta per salvare la nota.',
      'speech_only_transcript': 'Testo riconosciuto della nota',
      'voice_prompt': 'Tocca Avvia dettatura e parla.',
      'global_language_hint': 'Lingua impostata nelle Impostazioni',
      'voice_note_failed': 'Impossibile salvare la nota. La trascrizione resta qui; riprova o scartala.',

      'dictation_language': 'Lingua di dettatura · tutte le note',
      'preferences_unsaved':
          'Lingua cambiata per questa sessione, ma impossibile salvarla.',
      'speech_settings': 'Impostazioni vocali di sistema',
      'assets': 'Il riconoscimento segnala questa lingua come non disponibile offline. L’elenco può essere incompleto: controlla le impostazioni di dettatura o scegli la lingua manualmente.',
      'permission': 'Accesso al microfono negato. Abilitalo nelle impostazioni dell’app per dettare. Puoi scrivere la nota.',
      'unsupported_locale': 'Il riconoscimento sul dispositivo non supporta questa lingua. Puoi scrivere la nota.',
      'no_speech': 'Nessuna voce riconosciuta. Controlla il microfono e riprova oppure scrivi la nota.',
      'recognizer_busy': 'Microfono o riconoscimento occupato. Chiudi altre app di registrazione e riprova.',
      'audio_error':
          'Impossibile avviare il microfono. Controlla i permessi e riprova.',

      'listen': 'Ascolta offline',
      'voice': 'Voce offline installata',
      'language': 'Lingua della voce',
      'play': 'Riproduci',
      'pause': 'Pausa',
      'resume': 'Riprendi',
      'stop': 'Interrompi',
      'previous': 'Frase precedente',
      'next': 'Frase successiva',
      'follow': 'Segui il passaggio',
      'speed': 'Velocità',
      'sleep': 'Timer di spegnimento',
      'off': 'Disattivato',
      'minutes': 'minuti',
      'close': 'Chiudi lettore audio',
      'loading': 'Ricerca delle voci installate…',
      'unavailable': 'Il motore non ha segnalato una voce offline per questa lingua. Controlla le voci rilevate per vedere cosa riporta ciascun motore.',
      'empty':
          'Nessun testo estratto leggibile. I file originali sono conservati.',
      'retry': 'Riprova',
      'dictate': 'Detta nota',
      'privacy': 'Il riconoscimento avviene sul dispositivo. Le registrazioni non vengono salvate. Solo il testo confermato entra nell’editor; salva la nota separatamente.',
      'start': 'Avvia dettatura',
      'finish': 'Termina dettatura',
      'insert': 'Inserisci testo',
      'discard': 'Scarta',
      'typed': 'Riconoscimento locale non disponibile per questa lingua oppure accesso al microfono negato. Puoi scrivere la nota.',
      'transcript': 'Rivedi e modifica la trascrizione',
      'recording': 'In ascolto…',
      'finalizing': 'Completamento…',
      'failed': 'Voce interrotta o non disponibile. Puoi continuare a modificare il testo.',
      'position': 'Impossibile salvare la posizione di ascolto.',
      'manual_language': 'Scegli un’altra lingua',
      'manual_language_hint': 'Usa una lingua anche se manca nell’elenco del sistema. La scelta non conferma che la voce o il modello di dettatura siano installati.',
      'language_tag': 'Codice lingua',
      'speech_diagnostics': 'Controlla voci rilevate',
      'diagnostics_unavailable':
          'I dettagli delle voci non sono disponibili su questo dispositivo.',
    },
  };
}

const speechLocales = {
  'en-US': 'English (US)',
  'en-GB': 'English (UK)',
  'es-ES': 'Español',
  'it-IT': 'Italiano',
};
String defaultSpeechLocale() {
  final language = PlatformDispatcher.instance.locale.languageCode;
  return language == 'it'
      ? 'it-IT'
      : language == 'es'
      ? 'es-ES'
      : 'en-US';
}

String speechErrorKey(String? code) =>
    const {
      'auto_dictation_unavailable',
      'assets',
      'local_recognizer_missing',
      'permission',
      'unsupported_locale',
      'no_speech',
      'recognizer_busy',
      'audio_error',
    }.contains(code)
    ? code!
    : 'typed';

/// Only known, content-free playback reasons reach the UI.
String playbackErrorKey(String? code) =>
    const {
      'playback_voice_rejected',
      'playback_assets',
      'playback_output',
      'playback_audio_focus',
      'playback_synthesis',
      'playback_service',
    }.contains(code)
    ? code!
    : 'playback_failed';
