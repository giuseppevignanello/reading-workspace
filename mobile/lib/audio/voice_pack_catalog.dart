/// Curated, hash-pinned assets. This catalog is bundled, never fetched at startup.
enum VoicePackKind { piper, supertonic }

class VoiceReference {
  final String id, name;
  final int speakerId;
  const VoiceReference(this.id, this.name, this.speakerId);
}

const supertonicVoices = [
  VoiceReference('sid-0', 'Supertonic · sid 0', 0),
  VoiceReference('sid-1', 'Supertonic · sid 1', 1),
  VoiceReference('sid-2', 'Supertonic · sid 2', 2),
  VoiceReference('sid-3', 'Supertonic · sid 3', 3),
  VoiceReference('sid-4', 'Supertonic · sid 4', 4),
  VoiceReference('sid-5', 'Supertonic · sid 5', 5),
  VoiceReference('sid-6', 'Supertonic · sid 6', 6),
  VoiceReference('sid-7', 'Supertonic · sid 7', 7),
  VoiceReference('sid-8', 'Supertonic · sid 8', 8),
  VoiceReference('sid-9', 'Supertonic · sid 9', 9),
];

const supertonicLocales = ['it-IT', 'es-ES', 'ca-ES', 'en-US'];

class VoicePack {
  final String id, name, locale, archive, sha256, model, attribution;
  final int downloadBytes;
  final VoicePackKind kind;
  final int maxInstalledBytes;
  const VoicePack({
    required this.id,
    required this.name,
    required this.locale,
    required this.archive,
    required this.sha256,
    required this.model,
    required this.downloadBytes,
    required this.attribution,
    this.kind = VoicePackKind.piper,
    this.maxInstalledBytes = 64 * 1024 * 1024,
  });
  bool get isSupertonic => kind == VoicePackKind.supertonic;
  String get voiceId =>
      '${isSupertonic ? 'local-supertonic-pack' : 'local-piper'}:$id';
  String get directory => archive.replaceFirst('.tar.bz2', '');
  Uri get url => Uri.https(
    'github.com',
    '/k2-fsa/sherpa-onnx/releases/download/tts-models/$archive',
  );
}

const voicePacks = [
  VoicePack(
    id: 'it-paola-medium-int8-v1',
    name: 'Paola',
    locale: 'it-IT',
    archive: 'vits-piper-it_IT-paola-medium-int8.tar.bz2',
    model: 'it_IT-paola-medium.onnx',
    downloadBytes: 21143212,
    sha256: '2b975ed305391c056944a4dde67ee754dd824099503a860295bb4c1d724662d8',
    attribution:
        'Piper · Paola Persico · Italian Voice Dataset (CC0-1.0). '
        'Model card: huggingface.co/rhasspy/piper-voices/blob/main/it/it_IT/paola/medium/MODEL_CARD',
  ),
  VoicePack(
    id: 'es-davefx-medium-int8-v1',
    name: 'Dave',
    locale: 'es-ES',
    archive: 'vits-piper-es_ES-davefx-medium-int8.tar.bz2',
    model: 'es_ES-davefx-medium.onnx',
    downloadBytes: 21171632,
    sha256: '8bb8ac1cefb727caec9bd9c6c3185c673c8b42c53bd29bb25d5a7715dac37125',
    attribution:
        'Piper · davefx · Nabu Casa voice dataset (CC0). '
        'Model card: huggingface.co/rhasspy/piper-voices/blob/main/es/es_ES/davefx/medium/MODEL_CARD',
  ),
  VoicePack(
    id: 'ca-ona-medium-int8-v1',
    name: 'Ona',
    locale: 'ca-ES',
    archive: 'vits-piper-ca_ES-upc_ona-medium-int8.tar.bz2',
    model: 'ca_ES-upc_ona-medium.onnx',
    downloadBytes: 21037706,
    sha256: '3df5cd549d74c9d38267dfbb68b7f919f63d4351d778733b99d4a21be5567cb4',
    attribution:
        'Piper · UPC / FestCat · upc_ona (CC BY-SA 3.0 ES). '
        'collectivat.cat/asr#upc-festcat-tts-corpora · '
        'creativecommons.org/licenses/by-sa/3.0/es/ · '
        'sherpa-onnx int8 conversion. Model card retained in the installed pack.',
  ),
  VoicePack(
    id: 'en-ljspeech-medium-int8-v1',
    name: 'LJ',
    locale: 'en-US',
    archive: 'vits-piper-en_US-ljspeech-medium-int8.tar.bz2',
    model: 'en_US-ljspeech-medium.onnx',
    downloadBytes: 21090429,
    sha256: '24dc3bd77dd48c291e52c297878d3437c9492f245d823d7f6a06c4bbb67f4b6b',
    attribution:
        'Piper · Bryce Beattie · LJ Speech dataset (public domain). '
        'keithito.com/LJ-Speech-Dataset/ · '
        'Model card: huggingface.co/rhasspy/piper-voices/blob/main/en/en_US/ljspeech/medium/MODEL_CARD',
  ),
  VoicePack(
    id: 'supertonic-3-expressive-int8-v1',
    name: 'Supertonic 3 numeric speakers',
    locale: 'multi',
    archive: 'sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2',
    model: '',
    downloadBytes: 128774318,
    sha256: '82fa96f91c4ef8abaae3a14a3f4153facf88bed821d1f7331cec2700f432c427',
    kind: VoicePackKind.supertonic,
    maxInstalledBytes: 256 * 1024 * 1024,
    attribution:
        'Supertonic 3 · Supertone Inc. · BigScience Open RAIL-M. '
        'Int8 conversion and sherpa-onnx runtime: Apache-2.0. '
        'Model archive and license retained in the installed pack.',
  ),
];
