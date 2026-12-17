/// Notifications du navigateur. Sur mobile et ordinateur, la version muette
/// est utilisée : il n'y a pas de navigateur.
library;

export 'notification_navigateur_muet.dart'
    if (dart.library.js_interop) 'notification_navigateur_web.dart';
