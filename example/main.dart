import 'package:material_ui/material_ui.dart';
import 'package:pylon_chat/pylon_chat.dart';

const config = PylonConfig(appId: '<APP_ID>');

const user = PylonUser(
  email: 'jo@example.com',
  name: 'Jo',
  emailHash: '<HMAC of email, from your backend>',
);

const ticketFormFields = {'company_name': 'Acme'};

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Boots Pylon in a hidden WebView so the first open is near instant. Takes
  // the same values as the view below.
  PylonChatView.preload(
    config: config,
    user: user,
    ticketFormFields: ticketFormFields,
  ).ignore();
  runApp(const MaterialApp(home: SupportPage()));
}

class SupportPage extends StatelessWidget {
  const SupportPage({super.key});

  /// Opens the chat, then runs [command] once it shows.
  void _open(
    BuildContext context, [
    void Function(PylonChatController controller)? command,
  ]) {
    final controller = PylonChatController();
    command?.call(controller);
    Navigator.of(context).push(
      PylonChatRoute<void>(
        builder: (_) => PylonChatView(
          config: config,
          user: user,
          ticketFormFields: ticketFormFields,
          controller: controller,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Support')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            FilledButton(
              onPressed: () => _open(context),
              child: const Text('Chat with us'),
            ),
            OutlinedButton(
              onPressed: () => _open(
                context,
                (chat) => chat.showTicketForm(
                  'support-ticket',
                  fields: {'subject': 'Refund'},
                ),
              ),
              child: const Text('Report a problem'),
            ),
          ],
        ),
      ),
    );
  }
}
