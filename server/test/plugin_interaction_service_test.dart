import 'package:test/test.dart';
import 'package:ypm_server/services/plugin_interaction_service.dart';

void main() {
  late PluginInteractionService interactions;

  setUp(() {
    interactions = PluginInteractionService();
  });

  test('sign-in prompts are scoped to plugin and account', () {
    expect(interactions.signInPrompt('source-a', 1), {
      'revision': 0,
      'prompt': null,
    });

    expect(interactions.beginSignIn('source-a', 1), isTrue);
    interactions.publishSignInPrompt('source-a', 1, {
      'qr': 'qr-data',
      'text': 'Scan to sign in',
    });
    expect(interactions.signInPrompt('source-a', 1), {
      'revision': 1,
      'prompt': {'qr': 'qr-data', 'text': 'Scan to sign in'},
    });

    // Neither another account nor another plugin can see this prompt.
    expect(interactions.signInPrompt('source-a', 2), {
      'revision': 0,
      'prompt': null,
    });
    expect(interactions.signInPrompt('source-b', 1), {
      'revision': 0,
      'prompt': null,
    });
  });

  test('only one sign-in flow per plugin/account can be active', () {
    expect(interactions.beginSignIn('source-a', 1), isTrue);
    expect(interactions.beginSignIn('source-a', 1), isFalse);
    expect(interactions.beginSignIn('source-a', 2), isTrue);
  });

  test('sign-in flow can be ended and restarted', () {
    expect(interactions.beginSignIn('source-a', 1), isTrue);
    interactions.publishSignInPrompt('source-a', 1, {'text': 'pending'});
    interactions.endSignIn('source-a', 1);

    expect(interactions.signInPrompt('source-a', 1), {
      'revision': 0,
      'prompt': null,
    });
    expect(interactions.beginSignIn('source-a', 1), isTrue);
  });

  test('closing a plugin clears all account sign-in flows for that plugin', () {
    interactions.beginSignIn('source-a', 1);
    interactions.beginSignIn('source-a', 2);
    interactions.beginSignIn('source-ab', 1);
    interactions.closePlugin('source-a');

    expect(interactions.signInPrompt('source-a', 1)['prompt'], isNull);
    expect(interactions.signInPrompt('source-a', 2)['prompt'], isNull);
    expect(interactions.signInPrompt('source-ab', 1), {
      'revision': 0,
      'prompt': null,
    });
    expect(interactions.beginSignIn('source-ab', 1), isFalse);
  });
}
