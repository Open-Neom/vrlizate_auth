import 'package:material_ui/material_ui.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';

/// Character layout layers for [VrSpatialKeyboard3D].
enum VrSpatialKeyboardLayer { lowercase, uppercase, symbols }

/// Ergonomic spatial keyboard designed for VR visors (dual-eye stereoscopic
/// HUD) and LinYuvo KS31-04 / Two Devices / gaze / touch input.
///
/// Includes one-tap email domain chips (`@gmail.com`, `@outlook.com`,
/// `@icloud.com`, `.com`, `.mx`) to drastically reduce typing friction in VR.
class VrSpatialKeyboard3D extends StatefulWidget {
  const VrSpatialKeyboard3D({
    super.key,
    required this.fieldLabel,
    required this.currentValue,
    required this.onInsertText,
    required this.onBackspace,
    required this.onDone,
    this.onClear,
    this.isSecret = false,
    this.showEmailChips = false,
    this.compact = false,
  });

  final String fieldLabel;
  final String currentValue;
  final ValueChanged<String> onInsertText;
  final VoidCallback onBackspace;
  final VoidCallback onDone;
  final VoidCallback? onClear;
  final bool isSecret;
  final bool showEmailChips;
  final bool compact;

  static const List<List<String>> lowercaseRows = <List<String>>[
    <String>['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'],
    <String>['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', '@'],
    <String>['z', 'x', 'c', 'v', 'b', 'n', 'm', '.', '_', '-'],
  ];

  static const List<List<String>> uppercaseRows = <List<String>>[
    <String>['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'],
    <String>['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L', '@'],
    <String>['Z', 'X', 'C', 'V', 'B', 'N', 'M', '.', '_', '-'],
  ];

  static const List<List<String>> symbolRows = <List<String>>[
    <String>['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
    <String>['!', '#', r'$', '%', '&', '*', '+', '=', '?', '/'],
    <String>['@', '.', '_', '-', ':', ';', '(', ')', '[', ']'],
  ];

  static const List<String> emailChips = <String>[
    '@gmail.com',
    '@outlook.com',
    '@icloud.com',
    '.com',
    '.mx',
  ];

  @override
  State<VrSpatialKeyboard3D> createState() => VrSpatialKeyboard3DState();
}

class VrSpatialKeyboard3DState extends State<VrSpatialKeyboard3D> {
  VrSpatialKeyboardLayer _layer = VrSpatialKeyboardLayer.lowercase;
  int _row = 0;
  int _col = 0;

  List<List<String>> get _rows => switch (_layer) {
    VrSpatialKeyboardLayer.lowercase => VrSpatialKeyboard3D.lowercaseRows,
    VrSpatialKeyboardLayer.uppercase => VrSpatialKeyboard3D.uppercaseRows,
    VrSpatialKeyboardLayer.symbols => VrSpatialKeyboard3D.symbolRows,
  };

  /// Moves the spatial key highlight via KS31-04 / D-Pad / analog stick.
  void moveSelection(int dRow, int dCol) {
    setState(() {
      final rows = _rows;
      _row = (_row + dRow) % rows.length;
      if (_row < 0) _row += rows.length;
      final len = rows[_row].length;
      _col = (_col + dCol) % len;
      if (_col < 0) _col += len;
    });
  }

  /// Activates the currently highlighted spatial key (Button A / ZR).
  void pressHighlightedKey() {
    final rows = _rows;
    final key = rows[_row][_col];
    widget.onInsertText(key);
  }

  /// Cycles between lowercase, uppercase, and numeric/symbol layers (Button Y).
  void cycleLayer() {
    setState(() {
      _layer = switch (_layer) {
        VrSpatialKeyboardLayer.lowercase => VrSpatialKeyboardLayer.uppercase,
        VrSpatialKeyboardLayer.uppercase => VrSpatialKeyboardLayer.symbols,
        VrSpatialKeyboardLayer.symbols => VrSpatialKeyboardLayer.lowercase,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final displayText = widget.isSecret
        ? '•' * widget.currentValue.length
        : widget.currentValue;
    final keyHeight = widget.compact ? 26.0 : 32.0;
    final fontSize = widget.compact ? 11.0 : 13.0;

    return VrGlassCard(
      padding: EdgeInsets.all(widget.compact ? 8 : 10),
      borderRadius: 14,
      borderColor: VrPalette.cyanAccent.withValues(alpha: 0.45),
      backgroundColor: VrPalette.obsidian.withValues(alpha: 0.94),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.keyboard_alt_outlined,
                size: 14,
                color: VrPalette.cyanAccent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${widget.fieldLabel}: ${displayText.isEmpty ? '…' : displayText}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: VrPalette.textPrimary,
                    fontSize: widget.compact ? 11 : 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: widget.onDone,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 26),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Listo',
                  style: TextStyle(
                    color: VrPalette.emerald,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (widget.showEmailChips) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final chip in VrSpatialKeyboard3D.emailChips)
                  InkWell(
                    onTap: () => widget.onInsertText(chip),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: VrPalette.cyanAccent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: VrPalette.cyanAccent.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        chip,
                        style: TextStyle(
                          color: VrPalette.iceAccent,
                          fontSize: widget.compact ? 10 : 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          for (var r = 0; r < rows.length; r++) ...[
            Row(
              children: [
                for (var c = 0; c < rows[r].length; c++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(1.5),
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _row = r;
                            _col = c;
                          });
                          widget.onInsertText(rows[r][c]);
                        },
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          height: keyHeight,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: r == _row && c == _col
                                ? VrPalette.cyanAccent.withValues(alpha: 0.28)
                                : VrPalette.surfaceElevated.withValues(
                                    alpha: 0.88,
                                  ),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: r == _row && c == _col
                                  ? VrPalette.cyanAccent
                                  : VrPalette.glassBorder,
                              width: r == _row && c == _col ? 1.4 : 0.7,
                            ),
                          ),
                          child: Text(
                            rows[r][c],
                            style: TextStyle(
                              color: VrPalette.textPrimary,
                              fontSize: fontSize,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              _ActionKey(
                label: switch (_layer) {
                  VrSpatialKeyboardLayer.lowercase => 'ABC',
                  VrSpatialKeyboardLayer.uppercase => '123',
                  VrSpatialKeyboardLayer.symbols => 'abc',
                },
                onTap: cycleLayer,
                compact: widget.compact,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _ActionKey(
                  label: 'Espacio',
                  onTap: () => widget.onInsertText(' '),
                  compact: widget.compact,
                ),
              ),
              const SizedBox(width: 4),
              _ActionKey(
                label: '⌫',
                onTap: widget.onBackspace,
                compact: widget.compact,
                accent: VrPalette.amber,
              ),
              if (widget.onClear != null) ...[
                const SizedBox(width: 4),
                _ActionKey(
                  label: 'Limpiar',
                  onTap: widget.onClear!,
                  compact: widget.compact,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionKey extends StatelessWidget {
  const _ActionKey({
    required this.label,
    required this.onTap,
    required this.compact,
    this.accent,
  });

  final String label;
  final VoidCallback onTap;
  final bool compact;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final border = accent ?? VrPalette.glassBorder;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: compact ? 26 : 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: (accent ?? VrPalette.surfaceElevated).withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border.withValues(alpha: 0.65)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: accent ?? VrPalette.textPrimary,
            fontSize: compact ? 10.5 : 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
