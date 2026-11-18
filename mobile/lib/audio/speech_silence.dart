import 'dart:typed_data';

/// Keep a short natural boundary, removing only near-silent generated padding.
/// Internal pauses and quiet consonants adjacent to speech are preserved.
Float32List trimSpeechPadding(Float32List samples, int sampleRate) {
  if (sampleRate <= 0 || samples.isEmpty) return samples;
  var first = 0, last = samples.length - 1;
  const threshold = 0.0005;
  while (first < samples.length && samples[first].abs() < threshold) {
    first++;
  }
  if (first == samples.length) return samples;
  while (last > first && samples[last].abs() < threshold) {
    last--;
  }
  final margin = (sampleRate * 0.04).round();
  final start = (first - margin).clamp(0, samples.length);
  final end = (last + 1 + margin).clamp(start, samples.length);
  return Float32List.sublistView(samples, start, end);
}
