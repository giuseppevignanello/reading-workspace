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
      'global_language_hint': 'Language set in Settings',
      'voice_note_failed': 'Could not save this note. Your transcription is kept here; try again or discard.',

      'dictation_language': 'Dictation language · all notes',
      'preferences_unsaved':
          'Language changed for this session, but could not be saved.',
      'speech_settings': 'System speech settings',
      'assets': 'The offline dictation language pack is unavailable. Check your system speech-recognition settings; reading voices use separate packages. You can still type your note.',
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
      'unavailable': 'Offline speech is unavailable. Install an offline voice for this language in system settings, then try again.',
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
    },
    'es': {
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
      'assets': 'El paquete de dictado sin conexión no está disponible. Revisa los ajustes de reconocimiento de voz; las voces de lectura usan paquetes distintos. Puedes escribir la nota.',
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
      'unavailable': 'La voz sin conexión no está disponible. Instala una voz sin conexión para este idioma en los ajustes del sistema e inténtalo de nuevo.',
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
    },
    'it': {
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
      'assets': 'Il pacchetto di dettatura offline non è disponibile. Controlla le impostazioni di riconoscimento vocale; le voci di lettura usano pacchetti separati. Puoi scrivere la nota.',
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
      'unavailable': 'Voce offline non disponibile. Installa una voce offline per questa lingua nelle impostazioni di sistema e riprova.',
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
