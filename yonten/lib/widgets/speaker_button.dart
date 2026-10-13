import 'package:flutter/material.dart';

import '../services/audio_service.dart';
import '../theme/colors.dart';
import '../theme/text.dart';
import 'ink_icons.dart';
import 'sticker_toast.dart';
import 'toy_button.dart';

/// Plays Monlam audio, and only Monlam audio (D66). Every word's button is
/// ready to tap (D77): if the sound hasn't been made yet, the first tap
/// asks for it, shows "Making the sound…" and plays it when it arrives.
/// If Monlam can't make it right now, a gentle "Sound is coming soon".
class SpeakerButton extends StatefulWidget {
  const SpeakerButton({
    super.key,
    required this.ready,
    required this.play,
    required this.toast,
    this.size = 56,
    this.what = 'it',
    this.caption = true,
  });

  /// True when the audio is known to exist, so a tap plays at once.
  final bool ready;
  final Future<PlayResult> Function() play;
  final StickerToastController toast;
  final double size;

  /// For the screen reader: "Hear [what]".
  final String what;

  /// Shows "Making the sound…" under the button while waiting. Where there's
  /// no room (a list tile), the message pops up as a toast instead.
  final bool caption;

  static const comingSoon = 'Sound is coming soon';
  static const making = 'Making the sound…';

  @override
  State<SpeakerButton> createState() => _SpeakerButtonState();
}

class _SpeakerButtonState extends State<SpeakerButton> {
  late bool _ready = widget.ready;
  bool _making = false;

  @override
  void didUpdateWidget(SpeakerButton old) {
    super.didUpdateWidget(old);
    if (widget.ready && !old.ready) _ready = true;
  }

  Future<void> _tap() async {
    if (_making) return; // already asked; it plays when it arrives
    if (!_ready) {
      setState(() => _making = true);
      if (!widget.caption) widget.toast.show(SpeakerButton.making);
    }
    final PlayResult result;
    try {
      result = await widget.play();
    } finally {
      if (mounted && _making) setState(() => _making = false);
    }
    if (!mounted) return;
    switch (result) {
      case PlayResult.played:
        if (!_ready) setState(() => _ready = true);
      case PlayResult.notReady:
        widget.toast.show(SpeakerButton.comingSoon);
      case PlayResult.soundOff:
        widget.toast.show('Sound is switched off');
    }
  }

  @override
  Widget build(BuildContext context) {
    final button = SizedBox.square(
      dimension: widget.size,
      child: ToyButton(
        semanticLabel: _making
            ? 'Hear ${widget.what}. ${SpeakerButton.making}'
            : 'Hear ${widget.what}',
        circle: true,
        color: _making ? YColors.skyTint : YColors.sky,
        padding: EdgeInsets.zero,
        onPressed: _tap,
        child: InkIcon(InkGlyph.speaker, size: widget.size * 0.5),
      ),
    );
    if (!widget.caption) return button;
    // Fixed width, so the caption appearing doesn't shift the page.
    return SizedBox(
      width: widget.size + 64,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          button,
          SizedBox(
            height: 20,
            child: _making
                ? Text(
                    SpeakerButton.making,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: YText.text(
                      12.5,
                      color: YColors.mutedStrong,
                      bold: true,
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
