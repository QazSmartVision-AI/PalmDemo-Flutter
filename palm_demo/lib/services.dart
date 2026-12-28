import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:qsvpalm/qsvpalm.dart';

import 'config.dart';
import 'palm_store.dart';

/// The shared SDK instance and enrolled-palm store.
class Services {
  static Future<QsvPalm>? _sdk;
  static Future<PalmStore>? _store;

  /// The SDK, created on first use with this app's license. Throws [PalmException] if the
  /// license can't be used.
  static Future<QsvPalm> sdk() => _sdk ??= QsvPalm.create(Config.license).catchError((Object e) {
        _sdk = null; // try again next time
        throw e;
      });

  static Future<PalmStore> store() => _store ??= () async {
        final dir = await getApplicationSupportDirectory();
        return PalmStore.open(Directory('${dir.path}/flutter_palms'));
      }();
}
