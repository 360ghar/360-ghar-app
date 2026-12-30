import 'dart:js_interop';

@JS('document.documentElement.style.setProperty')
external void _setProperty(String name, String value);

/// Puts the map credit [top] px under the top of the map. The web map plugin
/// has no margins, so web/index.html reads this property.
void placeMapCredit(double top) => _setProperty('--explore-credit-top', '${top}px');
