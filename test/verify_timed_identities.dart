import '../lib/features/live/timed_read_identity.dart';
import 'fixtures/timed_identity_vectors.dart';

// Runs in the Dart VM and as compiled JavaScript to cover web numeric encoding.
void main() {
  for (var i = 0; i < timedIdentityVectors.length; i++) {
    final value = timedIdentityVectors[i];
    final bank = value['bank'] as Map, state = value['state'] as Map;
    if (timedObservationKey(bank, state) != value['observationKey'] ||
        timedMembershipVersion(bank) != value['membershipVersion']) {
      throw StateError('Python/Dart timed identity mismatch at vector $i');
    }
  }
  print('PASS: ${timedIdentityVectors.length} Python/Dart timed receipt identities');
}
