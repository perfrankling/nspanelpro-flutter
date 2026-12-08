import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/dashboard.dart';
import '../util/color.dart';
import '../util/custom_icons.dart';
import 'theme.dart';

class ChipSpec {
  const ChipSpec({required this.label, this.icon, required this.onTap, this.disabled = false});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool disabled;
}

/// The control cards' look options, read the way the web cards read them:
/// show_icon, text_background (the plates behind the text in the horizontal
/// layout), text_color (name, state line and value - not the icon, which says
/// on or off) and show_value.
class CardLook {
  CardLook(CardConfig c)
      : showIcon = c.boolOr('show_icon', true),
        plates = c.boolOr('text_background', true),
        showValue = c.boolOr('show_value', true),
        showState = c.boolOr('show_state', true),
        autoText = c.str('text_color') == 'auto',
        textColor = c.str('text_color') == 'auto' ? null : parseColour(c.str('text_color'));
  final bool showIcon, plates, showValue;

  /// show_state: false - no state line under the name.
  final bool showState;

  /// text_color: auto - dark where the text crosses the fill, white elsewhere.
  final bool autoText;
  final Color? textColor;

  /// The value's colour: text_color, or the usual white.
  Color get text => textColor ?? Ns.text;
}

/// The control surface every "set a level" card is built on: a tinted block
/// that fills the card to the value, the level line on its edge, text on top,
/// and the gesture engine - drag anywhere to set, tap, long-press.
///
/// What runs during a drag: one transform. The fill is a FractionalTranslation
/// of a full-size block, so tracking the finger is compositor work, and the
/// parent owns the value so nothing here allocates per frame beyond the
/// rebuild itself. Nothing is sent to HA until the finger lifts.
class FillCard extends StatefulWidget {
  const FillCard({
    super.key,
    required this.height,
    required this.accent,
    required this.fill,
    required this.fillOpacity,
    required this.title,
    required this.sub,
    this.fromTop = false,
    this.horizontal = false,
    this.solid = false,
    this.dragSign = 1,
    this.on = false,
    this.broken = false,
    this.leading,
    this.value,
    this.chips = const [],
    this.chips2 = const [],
    this.opaqueChips = false,
    this.plates = true,
    this.textColor,
    this.splitText = false,
    this.showState = true,
    this.dragTravel,
    this.onTap,
    this.onLongPress,
    this.onDragValue,
    this.onDragEnd,
    this.onDragCancel,
  });

  final double height;
  final Color accent;
  final double fill;
  final double fillOpacity;
  final bool fromTop;

  /// fill_direction: horizontal. The fill runs from the left, a sideways drag
  /// sets it (the vertical one goes to whatever holds the card), and the name
  /// sits beside the icon on a plate in the card's own colour, centred in the
  /// height the chips leave. With [fromTop] the block is a cover's blind,
  /// coming in from the left.
  final bool horizontal;

  /// fill_style: solid - the accent as given, opaque, instead of the tint.
  final bool solid;

  /// +1: a drag the way the fill grows raises the value. A sideways cover
  /// passes -1: its fill is the blind, and dragging right brings it down.
  final double dragSign;
  final bool on;
  final bool broken;
  final Widget? leading;
  final Widget? value;
  final String title;
  final String sub;
  final List<ChipSpec> chips;
  final List<ChipSpec> chips2;
  final bool opaqueChips;

  /// text_background: false - no plates behind the text sideways, so it sits
  /// on the fill with only its shadow.
  final bool plates;

  /// text_color, for the name and the state line (the value is the card's).
  final Color? textColor;

  /// text_color: auto. The text is drawn twice: white, and a near-black copy
  /// clipped to exactly what the fill covers, so the words turn dark where
  /// they cross the fill. The clip follows the fill's own animation and the
  /// copy sits behind a RepaintBoundary, so a drag moves a clip edge and
  /// repaints no text.
  final bool splitText;

  /// show_state: false - the name alone, no state line under it.
  final bool showState;
  final double? dragTravel;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<double>? onDragValue;
  final ValueChanged<double>? onDragEnd;
  final VoidCallback? onDragCancel;

  @override
  State<FillCard> createState() => _FillCardState();
}

class _FillCardState extends State<FillCard> {
  bool _dragging = false;
  bool _cancelled = false;
  double _start = 0;
  double _d = 0;
  double _last = 0;

  /// Whether the drag has moved along its axis. A recogniser can win the arena
  /// by default when the finger lifts with nothing else claiming it - a
  /// vertical swipe across a horizontal card - and that is not a drag: it
  /// must not commit anything.
  bool _moved = false;

  bool get _interactive => !widget.broken;

  void _onDragStart(DragStartDetails d) {
    _dragging = true;
    _start = widget.fill;
    _d = 0;
    _last = widget.fill;
    _moved = false;
    setState(() {});
  }

  void _onDragUpdate(DragUpdateDetails d) {
    // _d is the drag in the direction the fill grows: right, or up
    final step = widget.horizontal ? d.delta.dx : -d.delta.dy;
    if (step == 0 && !_moved) return;
    if (!_moved) HapticFeedback.selectionClick();
    _moved = true;
    _d += step;
    final travel = widget.dragTravel ?? (widget.horizontal ? context.size?.width : null) ?? widget.height;
    _last = (_start + widget.dragSign * _d / travel).clamp(0.0, 1.0);
    widget.onDragValue?.call(_last);
  }

  void _onDragEnd(DragEndDetails d) {
    _dragging = false;
    // Flutter ends an accepted drag even for PointerCancelEvent. Only a
    // released pointer may commit a value to the user's device.
    if (_cancelled) {
      widget.onDragCancel?.call();
    } else if (_moved) {
      HapticFeedback.lightImpact();
      widget.onDragEnd?.call(_last);
    }
    setState(() {});
  }

  void _onDragCancel() {
    // Losing the gesture arena to a tap or hold is not an aborted drag.
    // Only discard a local drag value after a drag actually started.
    if (!_dragging) return;
    _dragging = false;
    widget.onDragCancel?.call();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final stops = tintStops(widget.accent);
    final canDrag = _interactive && widget.onDragValue != null;
    final vDrag = canDrag && !widget.horizontal;
    final hDrag = canDrag && widget.horizontal;

    return Listener(
      onPointerDown: (_) { _cancelled = false; },
      onPointerCancel: (_) { _cancelled = true; },
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _interactive && widget.onTap != null
          ? () {
              HapticFeedback.lightImpact();
              widget.onTap!();
            }
          : null,
      onLongPress: _interactive && widget.onLongPress != null
          ? () {
              HapticFeedback.mediumImpact();
              widget.onLongPress!();
            }
          : null,
      onVerticalDragStart: vDrag ? _onDragStart : null,
      onVerticalDragUpdate: vDrag ? _onDragUpdate : null,
      onVerticalDragEnd: vDrag ? _onDragEnd : null,
      onVerticalDragCancel: vDrag ? _onDragCancel : null,
      onHorizontalDragStart: hDrag ? _onDragStart : null,
      onHorizontalDragUpdate: hDrag ? _onDragUpdate : null,
      onHorizontalDragEnd: hDrag ? _onDragEnd : null,
      onHorizontalDragCancel: hDrag ? _onDragCancel : null,
      child: Opacity(
        opacity: widget.broken ? .45 : 1,
        child: Container(
          height: widget.height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Ns.surface,
            borderRadius: CardRadius.card(context),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // the fill: a block that slides. Transform only.
              TweenAnimationBuilder<double>(
                tween: Tween(end: widget.fill),
                duration: _dragging ? Duration.zero : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                builder: (_, v, child) => FractionalTranslation(
                  translation: widget.horizontal
                      ? (widget.fromTop ? Offset(-v, 0) : Offset(v - 1, 0))
                      : (widget.fromTop ? Offset(0, -v) : Offset(0, 1 - v)),
                  child: child,
                ),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: widget.fillOpacity),
                  duration: const Duration(milliseconds: 180),
                  builder: (_, o, _) => _FillBlock(
                    strong: widget.solid
                        ? widget.accent.withValues(alpha: o)
                        : stops.strong.withValues(alpha: stops.strong.a * o),
                    weak: widget.solid
                        ? widget.accent.withValues(alpha: o)
                        : stops.weak.withValues(alpha: stops.weak.a * o),
                    line: widget.accent.withValues(alpha: o),
                    fromTop: widget.fromTop,
                    horizontal: widget.horizontal,
                  ),
                ),
              ),
              if (widget.broken)
                const Positioned(
                  top: 12,
                  right: 14,
                  child: Text('OFFLINE',
                      style: TextStyle(
                          color: Ns.danger, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1)),
                ),
              // white, the text a card always has; without a shadow under
              // text_color: auto, where it would halo the dark copy's letters
              if (widget.splitText) ValueTone(plain: true, child: _textLayer()) else _textLayer(),
              if (widget.splitText)
                Positioned.fill(
                  child: IgnorePointer(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: widget.fill),
                      duration: _dragging ? Duration.zero : const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, child) => ClipRect(
                        clipper: _FillClip(v, horizontal: widget.horizontal, fromTop: widget.fromTop),
                        child: child,
                      ),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: widget.fillOpacity),
                        duration: const Duration(milliseconds: 180),
                        builder: (_, o, child) => Opacity(opacity: o, child: child),
                        child: RepaintBoundary(
                          child: ValueTone(color: _dark, plain: true, child: _textLayer(dark: true)),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  static const _dark = Color(0xFF141414);

  TextStyle _name(bool dark) => dark
      ? nameStyle.copyWith(color: _dark, shadows: const [])
      : nameStyle.copyWith(color: widget.textColor ?? nameStyle.color, shadows: widget.splitText ? const [] : null);
  TextStyle _sub(bool dark) => dark
      ? subStyle.copyWith(color: _dark.withValues(alpha: .72), shadows: const [])
      : subStyle.copyWith(
          color: widget.textColor?.withValues(alpha: .72) ?? subStyle.color,
          shadows: widget.splitText ? const [] : null);

  /// In the dark copy everything but the words keeps its place and is not
  /// drawn: icon, art, chips. The white layer has those.
  Widget _keep(Widget w, bool dark) =>
      dark ? Visibility(visible: false, maintainSize: true, maintainAnimation: true, maintainState: true, child: w) : w;

  List<Widget> _words(bool dark) => [
        Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _name(dark)),
        if (widget.showState) Text(widget.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: _sub(dark)),
      ];

  Widget _textLayer({bool dark = false}) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: widget.horizontal ? _sideways(dark) : _upright(dark),
      );

  /// The vertical layout: icon and value along the top, the name, state line
  /// and chips at the bottom.
  Widget _upright(bool dark) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.leading != null) _keep(widget.leading!, dark),
              const Spacer(),
              if (widget.value != null) widget.value!,
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ..._words(dark),
              if (widget.chips.isNotEmpty)
                _keep(ChipRow(chips: widget.chips, on: widget.on, opaque: widget.opaqueChips), dark),
              if (widget.chips2.isNotEmpty)
                _keep(ChipRow(chips: widget.chips2, on: widget.on, opaque: widget.opaqueChips), dark),
            ],
          ),
        ],
      );

  /// The horizontal layout: icon and name on one plate, the value on another,
  /// both in the card's own colour so they only show where the fill runs under
  /// them, centred in the height above the chips. On a card too low for the
  /// plates they overflow evenly up and down rather than off the bottom.
  Widget _sideways(bool dark) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: OverflowBox(
              minHeight: 0,
              maxHeight: double.infinity,
              // The value plate takes what it needs and the name's plate every
              // other pixel, as the web card's flex: 0 1 auto does; a Spacer
              // here would split the free width and halve the name.
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      // no icon: the text needs the plate's own inset; no
                      // plate: the text lines up with the card's padding
                      padding: EdgeInsets.fromLTRB(
                          !widget.plates ? 0 : (widget.leading == null ? 16 : 8), 8, widget.plates ? 16 : 0, 8),
                      decoration: widget.plates && !dark
                          ? BoxDecoration(color: Ns.surface, borderRadius: CardRadius.inner(context, 20))
                          : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.leading != null) ...[_keep(widget.leading!, dark), const SizedBox(width: 12)],
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: _words(dark),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (widget.value != null)
                    Container(
                      margin: const EdgeInsets.only(left: 12),
                      padding: EdgeInsets.fromLTRB(12, 4, widget.plates ? 12 : 0, 8),
                      decoration: widget.plates && !dark
                          ? BoxDecoration(color: Ns.surface, borderRadius: CardRadius.inner(context, 16))
                          : null,
                      child: widget.value,
                    ),
                ],
              ),
            ),
          ),
          if (widget.chips.isNotEmpty)
            _keep(ChipRow(chips: widget.chips, on: widget.on, opaque: widget.opaqueChips, horizontal: true), dark),
          if (widget.chips2.isNotEmpty)
            _keep(ChipRow(chips: widget.chips2, on: widget.on, opaque: widget.opaqueChips, horizontal: true), dark),
        ],
      );
}

/// The part of the card the fill covers, in the fill's own geometry: from the
/// bottom (vertical), from the left (horizontal), and for a cover's blind -
/// [fromTop] - the 1 - value it hangs down or across.
class _FillClip extends CustomClipper<Rect> {
  _FillClip(this.v, {required this.horizontal, required this.fromTop});
  final double v;
  final bool horizontal, fromTop;

  @override
  Rect getClip(Size size) {
    final f = (fromTop ? 1 - v : v).clamp(0.0, 1.0);
    if (horizontal) return Rect.fromLTWH(0, 0, size.width * f, size.height);
    return fromTop
        ? Rect.fromLTWH(0, 0, size.width, size.height * f)
        : Rect.fromLTWH(0, size.height * (1 - f), size.width, size.height * f);
  }

  @override
  bool shouldReclip(_FillClip old) => old.v != v || old.horizontal != horizontal || old.fromTop != fromTop;
}

/// What the value is drawn in, from above: the dark copy's near-black, and
/// no shadow (plain) under text_color: auto. ValueText asks; nothing else does.
class ValueTone extends InheritedWidget {
  const ValueTone({super.key, this.color, this.plain = false, required super.child});
  final Color? color;
  final bool plain;

  static ValueTone? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ValueTone>();

  @override
  bool updateShouldNotify(ValueTone old) => old.color != color || old.plain != plain;
}

/// How many chip rows a horizontal card has room for, in order: each is 56px
/// plus a 12px gap, and the plate row keeps 56px of the height inside the
/// padding. A vertical card shows them all, as it always has.
int chipRowsThatFit(double height, {required bool horizontal}) {
  if (!horizontal) return 2;
  final room = height - 36 - 56;
  return room < 68 ? 0 : (room < 136 ? 1 : 2);
}

class _FillBlock extends StatelessWidget {
  const _FillBlock({
    required this.strong,
    required this.weak,
    required this.line,
    required this.fromTop,
    this.horizontal = false,
  });
  final Color strong, weak, line;
  final bool fromTop, horizontal;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              // strongest at the level edge: the top, or sideways the right
              gradient: LinearGradient(
                begin: horizontal ? Alignment.centerRight : Alignment.topCenter,
                end: horizontal ? Alignment.centerLeft : Alignment.bottomCenter,
                colors: [strong, weak],
              ),
            ),
          ),
          // the level itself, unmistakable at arm's length
          if (horizontal)
            Positioned(top: 0, bottom: 0, right: 0, width: 3, child: ColoredBox(color: line))
          else
            Positioned(
              left: 0,
              right: 0,
              top: fromTop ? null : 0,
              bottom: fromTop ? 0 : null,
              height: 3,
              child: ColoredBox(color: line),
            ),
        ],
      );
}

const nameStyle = TextStyle(
    color: Ns.text, fontSize: 22, fontWeight: FontWeight.w600, height: 28 / 22, letterSpacing: -.2, shadows: Ns.shadow);
const subStyle = TextStyle(
    color: Color(0xB8FFFFFF), fontSize: 15, fontWeight: FontWeight.w500, height: 20 / 15, shadows: Ns.shadow);

/// The big number in the top-right of a control card: `68` and a smaller `%`.
class ValueText extends StatelessWidget {
  const ValueText(this.value, {super.key, this.unit = '', this.size = 40, this.color = Ns.text, this.caption});
  final String value;
  final String unit;
  final double size;

  /// Ns.text, or grey for a muted player.
  final Color color;

  /// A line under the number: the media card's `0–30` while the scale is zoomed.
  final String? caption;

  @override
  Widget build(BuildContext context) {
    // a ValueTone above - the dark copy, or text_color: auto - has the say
    final t = ValueTone.maybeOf(context);
    final tone = t?.color ?? color;
    final shadow = t?.plain == true ? null : Ns.shadow;
    final number = Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(
                text: value,
                style: TextStyle(
                    fontSize: size,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.8,
                    height: 1,
                    color: tone,
                    fontFeatures: Ns.tabular,
                    shadows: shadow)),
            if (unit.isNotEmpty)
              TextSpan(
                  text: unit,
                  style: TextStyle(
                      fontSize: size / 2,
                      fontWeight: FontWeight.w600,
                      color: tone.withValues(alpha: .65),
                      shadows: shadow)),
          ]),
        ),
      );
    if (caption == null) return number;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        number,
        const SizedBox(height: 4),
        Text(caption!, style: TextStyle(color: tone, fontSize: 13, fontWeight: FontWeight.w600, shadows: shadow)),
      ],
    );
  }
}

/// The rounded square that holds a card's icon.
class IconBox extends StatelessWidget {
  const IconBox(this.icon, {super.key, this.on = false, this.color, this.name});
  final IconData icon;
  final bool on;
  final Color? color;

  /// The configured name, when it may be a custom: icon drawn from a path;
  /// [icon] is what shows when it is not one.
  final String? name;

  @override
  Widget build(BuildContext context) {
    final path = customIconPath(name);
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: on ? .16 : .10),
        borderRadius: CardRadius.inner(context, 16),
      ),
      child: path != null
          ? Center(child: PathIcon(path, size: 30, color: color ?? Ns.text))
          : Icon(icon, size: 30, color: color ?? Ns.text),
    );
  }
}

/// A row of 56px chips - presets, transport, favourites.
class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.chips, this.on = false, this.opaque = false, this.horizontal = false});
  final List<ChipSpec> chips;
  final bool on;
  final bool opaque;

  /// The card's drag axis: a chip claims that one only, so a drag started on
  /// a chip never moves the level and the other axis still reaches the pager.
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final bg = opaque
        ? Ns.surface2
        : (on ? Colors.black.withValues(alpha: .34) : Colors.white.withValues(alpha: .10));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          for (var i = 0; i < chips.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _Chip(spec: chips[i], bg: bg, horizontal: horizontal)),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.spec, required this.bg, this.horizontal = false});
  final ChipSpec spec;
  final Color bg;
  final bool horizontal;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: spec.disabled
            ? () {} // Claim the tap so it cannot toggle the card underneath.
            : () {
                HapticFeedback.lightImpact();
                spec.onTap();
              },
        // Claim the gestures the card would otherwise take from a chip: a
        // drag or hold that starts on a button should not move the level.
        onVerticalDragStart: horizontal ? null : (_) {},
        onHorizontalDragStart: horizontal ? (_) {} : null,
        onLongPress: () {},
        child: Opacity(
          opacity: spec.disabled ? .35 : 1,
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, borderRadius: CardRadius.inner(context, 14)),
            child: spec.icon != null && spec.label.isEmpty
                ? Icon(spec.icon, size: 26, color: Colors.white)
                : Text(spec.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ),
      );
}
