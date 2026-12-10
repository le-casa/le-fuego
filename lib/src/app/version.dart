/// The app's version, as the About screen shows it.
///
/// Kept by hand beside the `version:` line of `pubspec.yaml`; a test fails
/// when the two differ. That saves a plugin to read it from the platform.
const String appVersion = '0.1.0';

/// Where the app's source is.
final Uri appSourceUrl = Uri.parse('https://github.com/le-casa/le-fuego');

/// Where "Tell us about your heater" leads: a new issue on the heater
/// library, which is where support for a heater is added. A proposal, see
/// `docs/decisions.md`.
final Uri tellUsUrl = Uri.parse(
  'https://github.com/le-casa/aio_cdh_dart/issues/new',
);
