import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Emits the current connectivity and every later change. Used by offline
/// notices to retry as soon as the device gets a network again.
final connectivityProvider = StreamProvider<List<ConnectivityResult>>((
  ref,
) async* {
  final connectivity = Connectivity();
  yield await connectivity.checkConnectivity();
  yield* connectivity.onConnectivityChanged;
});

bool hasNetworkConnection(List<ConnectivityResult> results) {
  return results.any((result) => result != ConnectivityResult.none);
}
