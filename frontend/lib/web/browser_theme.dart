import 'package:web/web.dart' as web;

void applyBrowserTheme(bool dark) {
  final document = web.document;
  document.documentElement?.setAttribute('data-theme', dark ? 'dark' : 'light');
  document
      .querySelector('meta[name="theme-color"]')
      ?.setAttribute('content', dark ? '#141217' : '#641832');
}
