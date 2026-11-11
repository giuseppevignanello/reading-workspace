import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import '../data/app_appearance.dart';
import '../data/reader_appearance.dart';
import '../data/store.dart';

/// The same persistent controls in workspace Settings and reader Settings.
class ReaderAppearancePanel extends StatefulWidget {
  final LocalStore store;
  final ValueChanged<ReaderAppearance>? onChanged;
  const ReaderAppearancePanel({super.key, required this.store, this.onChanged});
  @override
  State<ReaderAppearancePanel> createState() => _ReaderAppearancePanelState();
}

class _ReaderAppearancePanelState extends State<ReaderAppearancePanel> {
  ReaderAppearance? _value;
  bool _saving = false;
  int _revision = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = await ReaderAppearance.load(widget.store);
      if (mounted) {
        setState(() {
          _value = value;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = tr(context, "Could not load text appearance."));
      }
    }
  }

  Future<void> _save(String key, String stored, ReaderAppearance value) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.setMeta(key, stored);
      if (!mounted) return;
      setState(() => _value = value);
      widget.onChanged?.call(value);
    } catch (_) {
      if (mounted) {
        setState(() {
          _revision++;
          _error = tr(context, "Could not save text appearance. Try again.");
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final enabled = value != null && !_saving;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.text_fields),
          title: Text(
            tr(context, "Text appearance"),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          subtitle: Text(
            tr(
              context,
              "Saved for all books in this workspace. Original PDF pages keep their own appearance.",
            ),
          ),
        ),
        if (value != null) ...[
          DropdownButtonFormField<double>(
            key: ValueKey('reader-size-${value.size}-$_revision'),
            initialValue: value.size,
            decoration: InputDecoration(
              labelText: tr(context, "Text size"),
              prefixIcon: Icon(Icons.format_size),
            ),
            items: ReaderAppearance.sizes
                .map(
                  (v) =>
                      DropdownMenuItem(value: v, child: Text('${v.toInt()}')),
                )
                .toList(),
            onChanged: !enabled
                ? null
                : (v) {
                    if (v != null) {
                      _save(
                        ReaderAppearance.sizeKey,
                        '$v',
                        value.copyWith(size: v),
                      );
                    }
                  },
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<ReaderFont>(
            key: ValueKey('reader-font-${value.font.name}-$_revision'),
            initialValue: value.font,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: tr(context, "Font"),
              prefixIcon: Icon(Icons.font_download_outlined),
            ),
            items: ReaderFont.values
                .map(
                  (v) => DropdownMenuItem(
                    value: v,
                    child: Text(
                      tr(context, v.label),
                      style: TextStyle(fontFamily: v.family),
                    ),
                  ),
                )
                .toList(),
            onChanged: !enabled
                ? null
                : (v) {
                    if (v != null) {
                      _save(
                        ReaderAppearance.fontKey,
                        v.name,
                        value.copyWith(font: v),
                      );
                    }
                  },
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<ReaderAlignment>(
            key: ValueKey(
              'reader-alignment-${value.alignment.name}-$_revision',
            ),
            initialValue: value.alignment,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: tr(context, "Text alignment"),
              prefixIcon: Icon(value.alignment.icon),
            ),
            items: ReaderAlignment.values
                .map(
                  (alignment) => DropdownMenuItem(
                    value: alignment,
                    child: Text(tr(context, alignment.label)),
                  ),
                )
                .toList(),
            onChanged: !enabled
                ? null
                : (alignment) {
                    if (alignment != null) {
                      _save(
                        ReaderAppearance.alignmentKey,
                        alignment.name,
                        value.copyWith(alignment: alignment),
                      );
                    }
                  },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.palette_outlined),
              SizedBox(width: 12),
              Expanded(child: Text(tr(context, "Reading background"))),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final bg in ReaderBackground.values)
                ChoiceChip(
                  label: Text(tr(context, bg.label)),
                  avatar: Icon(
                    bg == ReaderBackground.system
                        ? Icons.brightness_auto
                        : Icons.circle,
                    color: bg == ReaderBackground.system ? null : bg.foreground,
                    size: 18,
                  ),
                  backgroundColor: bg.background,
                  selectedColor: bg.background,
                  labelStyle: TextStyle(color: bg.foreground),
                  checkmarkColor: bg.foreground,
                  selected: bg == value.background,
                  onSelected: !enabled
                      ? null
                      : (_) => _save(
                          ReaderAppearance.backgroundKey,
                          bg.name,
                          value.copyWith(background: bg),
                        ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: appAppearance,
            builder: (context, mode, _) => Container(
              key: const ValueKey('reader-appearance-preview'),
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: value.surface(mode == ThemeMode.dark),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Text(
                textAlign: value.alignment.textAlign,
                tr(context, "A quiet moment to read.\nAa · àèìòù · 0123456789"),
                style: TextStyle(
                  fontFamily: value.font.family,
                  fontSize: value.size,
                  height: 1.75,
                  color: value.text(mode == ThemeMode.dark),
                ),
              ),
            ),
          ),
        ] else if (_error == null)
          Text(tr(context, "Loading text appearance…")),
        if (_saving) Text(tr(context, "Saving text appearance…")),
        if (_error != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
          if (value == null)
            TextButton(onPressed: _load, child: Text(tr(context, "Retry"))),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}
