import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:html' as web;
import 'dart:js_util' as js_util;
import 'dart:js' as js;
import 'package:js/js.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;

@JS('google.accounts.id')
external GoogleAccountsId get googleAccountsId;

@JS()
@anonymous
class GoogleAccountsId {
  external void initialize(dynamic config);
  external void renderButton(web.Element element, dynamic config);
  external void prompt(Function(dynamic) callback);
}

class GoogleSignInButton extends StatefulWidget {
  final VoidCallback? onSignInComplete;

  const GoogleSignInButton({super.key, this.onSignInComplete});

  @override
  State<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<GoogleSignInButton> {
  bool _isInitialized = false;
  bool _isSigningIn = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb && !_isInitialized) {
      _initializeGoogleSignIn();
    }
  }

  void _initializeGoogleSignIn() async {
    try {
      await _ensureGoogleScriptLoaded();

      // Google Sign-In を初期化（ボタンはレンダリングしない）
      googleAccountsId.initialize(
        js_util.jsify({
          'client_id':
              '478374157112-061kr6j64gvnlve9td492qvc616dmnla.apps.googleusercontent.com',
          'callback': js.allowInterop((response) {
            _handleCredentialResponse(response);
          }),
          'auto_select': false,
          'cancel_on_tap_outside': true,
        }),
      );

      setState(() {
        _isInitialized = true;
      });

      debugPrint('Google Sign-In initialized successfully');
    } catch (e) {
      debugPrint('Error initializing Google Sign-In: $e');
      setState(() {
        _isInitialized = true; // フォールバック認証を使用
      });
    }
  }

  Future<void> _ensureGoogleScriptLoaded() async {
    // Google Sign-In APIが利用可能かチェック
    if (js_util.getProperty(web.window, 'google') == null) {
      debugPrint('Google script not loaded, loading now...');

      // Google Sign-In スクリプトを動的に読み込み
      final script = web.ScriptElement()
        ..src = 'https://accounts.google.com/gsi/client'
        ..async = true
        ..defer = true;

      web.document.head?.append(script);

      // スクリプトの読み込み完了を待機
      await Future.delayed(const Duration(milliseconds: 1500));

      // 再度チェック
      if (js_util.getProperty(web.window, 'google') == null) {
        throw Exception('Google script failed to load');
      }
    }
  }

  void _handleGoogleSignIn() async {
    if (_isSigningIn) return;

    setState(() {
      _isSigningIn = true;
    });

    try {
      // まずGoogle Sign-In APIを使用してみる
      if (js_util.getProperty(web.window, 'google') != null) {
        googleAccountsId.prompt(
          js.allowInterop((notification) {
            final isNotDisplayed = js_util.getProperty<bool>(
              notification,
              'isNotDisplayed',
            );
            final isSkipped = js_util.getProperty<bool>(
              notification,
              'isSkippedMoment',
            );

            if (isNotDisplayed || isSkipped) {
              debugPrint(
                'Google Sign-In was skipped or not displayed, trying fallback',
              );
              _handleFallbackSignIn();
            }
          }),
        );
      } else {
        // Google APIが利用できない場合はフォールバック
        _handleFallbackSignIn();
      }
    } catch (e) {
      debugPrint('Google Sign-In error: $e');
      _handleFallbackSignIn();
    }
  }

  void _handleFallbackSignIn() async {
    try {
      // Firebase AuthのGoogle認証を直接使用
      final googleProvider = firebase_auth.GoogleAuthProvider();
      googleProvider.addScope('email');
      googleProvider.addScope('profile');

      final result = await firebase_auth.FirebaseAuth.instance.signInWithPopup(
        googleProvider,
      );

      if (result.user != null) {
        debugPrint('Fallback Google Sign-In successful');
        widget.onSignInComplete?.call();
      }
    } catch (e) {
      debugPrint('Fallback sign in error: $e');
      // エラーハンドリング
    } finally {
      if (mounted) {
        setState(() {
          _isSigningIn = false;
        });
      }
    }
  }

  void _handleCredentialResponse(dynamic response) async {
    if (_isSigningIn) return;

    try {
      final idToken = js_util.getProperty<String>(response, 'credential');

      if (idToken != null) {
        debugPrint('ID Token received');

        final credential = firebase_auth.GoogleAuthProvider.credential(
          idToken: idToken,
        );

        final result = await firebase_auth.FirebaseAuth.instance
            .signInWithCredential(credential);

        if (result.user != null) {
          debugPrint('Google Sign-In successful: ${result.user?.email}');
          widget.onSignInComplete?.call();
        } else {
          debugPrint('Sign in result is null');
        }
      } else {
        debugPrint('No ID token found in response');
      }
    } catch (e) {
      debugPrint('Sign in error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSigningIn = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) {
      return const SizedBox(
        height: 50,
        width: 240,
        child: Center(child: Text('Web only')),
      );
    }

    return ElevatedButton.icon(
      onPressed: _isInitialized && !_isSigningIn ? _handleGoogleSignIn : null,
      icon: _isSigningIn
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            )
          : _googleIcon(),
      label: Text(_isSigningIn ? 'サインイン中...' : 'Googleでサインイン'),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.red, // Googleの色に合わせて
        foregroundColor: Colors.white,
        minimumSize: const Size(260, 50),
        disabledBackgroundColor: Colors.grey,
      ),
    );
  }

  Widget _googleIcon() {
    return Container(
      width: 18,
      height: 18,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      child: const Center(
        child: Text(
          'G',
          style: TextStyle(
            color: Colors.red,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}
