import 'package:flutter/widgets.dart';

class GoogleSignInButton extends StatelessWidget {
  final VoidCallback? onSignInComplete;

  const GoogleSignInButton({super.key, this.onSignInComplete});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 50,
      width: 240,
      child: Center(child: Text('Google Sign-In (Webのみ対応)')),
    );
  }
}
