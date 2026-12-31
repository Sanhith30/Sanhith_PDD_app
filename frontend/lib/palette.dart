part of 'design.dart';

extension SentryAppearance on BuildContext {
  SentryPalette get palette {
    final theme = Theme.of(this);
    return theme.extension<SentryPalette>() ??
        (theme.brightness == Brightness.dark
            ? const SentryPalette.dark()
            : const SentryPalette.light());
  }
}

/// Semantic colors for clinical screens. MaterialApp animates the same blend
/// for custom surfaces, text, charts and the built-in Material controls.
@immutable
class SentryPalette extends ThemeExtension<SentryPalette> {
  const SentryPalette.light() : _blend = 0;
  const SentryPalette.dark() : _blend = 1;
  const SentryPalette._(this._blend);
  final double _blend;
  bool get isDark => _blend >= .5;

  @override
  SentryPalette copyWith() => this;

  @override
  SentryPalette lerp(covariant SentryPalette? other, double t) {
    if (other == null || other._blend == _blend) return this;
    return SentryPalette._(_blend + (other._blend - _blend) * t);
  }

  Color tone(Color light, Color dark) {
    if (_blend == 0) return light;
    if (_blend == 1) return dark;
    return Color.lerp(light, dark, _blend)!;
  }

  Color get paper => tone(Sentry.paper, const Color(0xFF131217));
  Color get surface => tone(Colors.white, const Color(0xFF201E25));
  Color get raised => tone(Colors.white, const Color(0xFF2B2730));
  Color get field => tone(Sentry.field, const Color(0xFF19171D));
  Color get ink => tone(Sentry.ink, const Color(0xFFF7F1F0));
  Color get secondary => tone(Sentry.secondary, const Color(0xFFC6BAC1));
  Color get subtle => tone(Colors.grey, const Color(0xFFB9AEB8));
  Color get line => tone(Sentry.line, const Color(0xFF48414C));
  Color get rose => tone(Sentry.rose, const Color(0xFF452637));
  Color get brand => tone(Sentry.brand, const Color(0xFFFFA7BD));
  Color get wine => tone(Sentry.wine, const Color(0xFFFFC3D1));
  Color get gold => tone(Sentry.gold, const Color(0xFFEAC384));

  // Solid controls retain white type. Their fills are deliberately darker
  // than the matching text and icon accents.
  Color get action => tone(Sentry.brand, const Color(0xFFAB365E));
  Color get actionDeep => tone(Sentry.wine, const Color(0xFF792341));
  Color get actionEnd => tone(const Color(0xFF9E2D4F), const Color(0xFFC03D65));
  Color get onAccent => tone(Colors.white, const Color(0xFF241822));
  Color get photoMat => tone(Sentry.ink, const Color(0xFF100F12));
  Color get warningText =>
      tone(const Color(0xFFC62828), const Color(0xFFFF989B));
  Color get high => tone(Sentry.high, const Color(0xFFFF989B));
  Color get intermediate => tone(Sentry.intermediate, const Color(0xFFFFCA80));
  Color get low => tone(Sentry.low, const Color(0xFF79DABB));
  Color get highSurface =>
      tone(const Color(0xFFFFEBEE), const Color(0xFF45242D));
  Color get intermediateSurface =>
      tone(const Color(0xFFFFF3DC), const Color(0xFF402F21));
  Color get lowSurface =>
      tone(const Color(0xFFE4F4ED), const Color(0xFF19372F));
  Color get visualScore =>
      tone(const Color(0xFF57687F), const Color(0xFFA9C9EF));

  TextStyle get header => Sentry.header.copyWith(color: ink);
  TextStyle get section => Sentry.section.copyWith(color: ink);
  BoxDecoration get cover => _blend == 0
      ? Sentry.cover
      : Sentry.cover.copyWith(
          image: DecorationImage(
            image: Sentry.cover.image!.image,
            alignment: Sentry.cover.image!.alignment,
            fit: Sentry.cover.image!.fit,
            colorFilter: ColorFilter.mode(
              tone(const Color(0x44300315), const Color(0x80140819)),
              BlendMode.srcOver,
            ),
          ),
        );
  OutlineInputBorder get outline =>
      Sentry.outline.copyWith(borderSide: BorderSide(color: line));
  List<BoxShadow> get lift => _blend == 0
      ? Sentry.lift
      : [
          Sentry.lift.first.copyWith(
            color: tone(Sentry.lift.first.color, const Color(0x52000000)),
          ),
          Sentry.lift.last.copyWith(
            color: tone(Sentry.lift.last.color, const Color(0x2B000000)),
          ),
        ];
  BoxDecoration get panel => _blend == 0
      ? Sentry.panel
      : Sentry.panel.copyWith(
          color: surface,
          border: Border.all(
            color: tone(const Color(0xFFEDE6E5), const Color(0xFF403945)),
          ),
          boxShadow: lift,
        );
  BoxDecoration get dock => _blend == 0
      ? Sentry.dock
      : Sentry.dock.copyWith(
          color: surface,
          boxShadow: [
            BoxShadow(
              color: tone(const Color(0x1053172B), const Color(0x48000000)),
              blurRadius: 22,
              offset: const Offset(0, -4),
            ),
          ],
        );
}
