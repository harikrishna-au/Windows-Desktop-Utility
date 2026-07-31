/// Product identity, in one place.
///
/// The name is a display string only: package identifiers, the engine binary, and the IPC contract
/// all keep their neutral internal names, so renaming the product touches this file and nothing
/// else.
abstract final class Branding {
  static const String productName = 'Strata';

  /// Shown in the window title bar alongside the product name.
  static const String tagline = 'Disk and application cleanup';
}
