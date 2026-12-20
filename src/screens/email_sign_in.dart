import 'dart:io';
import 'dart:math';
import 'dart:convert';
import 'dart:async';

import 'package:uuid/uuid.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crop_your_image/crop_your_image.dart';

// ===== 新規追加: メールサインイン・サインアップ画面 =====
class EmailSignInScreen extends StatefulWidget {
  final AuthService authService;

  const EmailSignInScreen({super.key, required this.authService});

  @override
  State<EmailSignInScreen> createState() => _EmailSignInScreenState();
}

class _EmailSignInScreenState extends State<EmailSignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _usernameController = TextEditingController();

  bool _isSignUp = false; // サインアップモードかどうか
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  void _toggleMode() {
    setState(() {
      _isSignUp = !_isSignUp;
      _errorMessage = null;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      firebase_auth.UserCredential? result;

      if (_isSignUp) {
        // サインアップ
        result = await widget.authService.signUpWithEmailAndPassword(
          _emailController.text.trim(),
          _passwordController.text,
          _usernameController.text.trim(),
        );

        if (result != null) {
          // メール確認の案内を表示
          _showEmailVerificationDialog();
        }
      } else {
        // サインイン
        result = await widget.authService.signInWithEmailAndPassword(
          _emailController.text.trim(),
          _passwordController.text,
        );

        if (result != null) {
          // メール確認状態をチェック
          await _checkEmailVerification(result.user!);
        }
      }
    } on firebase_auth.FirebaseAuthException catch (e) {
      setState(() {
        _errorMessage = _getErrorMessage(e.code);
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'エラーが発生しました: $e';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // メール確認状態をチェックする新しいメソッド
  Future<void> _checkEmailVerification(firebase_auth.User user) async {
    // ユーザー情報を再読み込みして最新の確認状態を取得
    await user.reload();
    final updatedUser = firebase_auth.FirebaseAuth.instance.currentUser;

    if (updatedUser != null && updatedUser.emailVerified) {
      // メール確認済みの場合、ログイン画面に戻る
      Navigator.of(context).pop();
    } else {
      // メール未確認の場合、ユーザーをサインアウトして確認を促す
      await firebase_auth.FirebaseAuth.instance.signOut();
      _showEmailNotVerifiedDialog();
    }
  }

  // メール未確認時のダイアログ
  void _showEmailNotVerifiedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('メール確認が必要です'),
        content: const Text(
          'アカウント作成時に送信された確認メールを確認してください。\n'
          'メールのリンクをクリックした後、再度サインインしてください。',
        ),
        actions: [
          TextButton(
            onPressed: () async {
              // 確認メールを再送信
              try {
                final currentUser =
                    firebase_auth.FirebaseAuth.instance.currentUser;
                if (currentUser != null && !currentUser.emailVerified) {
                  await currentUser.sendEmailVerification();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('確認メールを再送信しました')),
                  );
                }
              } catch (e) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('メール送信に失敗しました')));
              }
            },
            child: const Text('確認メールを再送信'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  String _getErrorMessage(String code) {
    switch (code) {
      case 'weak-password':
        return 'パスワードが弱すぎます';
      case 'email-already-in-use':
        return 'このメールアドレスは既に使用されています';
      case 'invalid-email':
        return 'メールアドレスの形式が正しくありません';
      case 'user-not-found':
        return 'ユーザーが見つかりません';
      case 'wrong-password':
        return 'パスワードが間違っています';
      case 'user-disabled':
        return 'このアカウントは無効化されています';
      default:
        return 'エラーが発生しました';
    }
  }

  void _showEmailVerificationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('メール確認'),
        content: const Text(
          'アカウントが作成されました。\n'
          'メールアドレスに確認リンクを送信しました。\n'
          'メールを確認してからサインインしてください。',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).pop(); // ログイン画面に戻る
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendPasswordResetEmail() async {
    if (_emailController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'メールアドレスを入力してください';
      });
      return;
    }

    try {
      await widget.authService.sendPasswordResetEmail(
        _emailController.text.trim(),
      );
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('パスワードリセットメールを送信しました')));
    } catch (e) {
      setState(() {
        _errorMessage = 'パスワードリセットメールの送信に失敗しました';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isSignUp ? 'アカウント作成' : 'メールでサインイン')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ユーザー名（サインアップ時のみ）
              if (_isSignUp) ...[
                TextFormField(
                  controller: _usernameController,
                  decoration: const InputDecoration(
                    labelText: 'ユーザー名',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'ユーザー名を入力してください';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
              ],

              // メールアドレス
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'メールアドレス',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'メールアドレスを入力してください';
                  }
                  if (!RegExp(
                    r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                  ).hasMatch(value)) {
                    return 'メールアドレスの形式が正しくありません';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // パスワード
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: 'パスワード',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility
                          : Icons.visibility_off,
                    ),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'パスワードを入力してください';
                  }
                  if (_isSignUp && value.length < 6) {
                    return 'パスワードは6文字以上で入力してください';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),

              // エラーメッセージ
              if (_errorMessage != null) ...[
                Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.red),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
              ],

              // サインイン/サインアップボタン
              ElevatedButton(
                onPressed: _isLoading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                ),
                child: _isLoading
                    ? const CircularProgressIndicator()
                    : Text(_isSignUp ? 'アカウント作成' : 'サインイン'),
              ),
              const SizedBox(height: 16),

              // パスワードリセット（サインイン時のみ）
              if (!_isSignUp) ...[
                TextButton(
                  onPressed: _sendPasswordResetEmail,
                  child: const Text('パスワードを忘れた場合'),
                ),
                const SizedBox(height: 16),
              ],

              // モード切り替え
              TextButton(
                onPressed: _toggleMode,
                child: Text(
                  _isSignUp ? 'すでにアカウントをお持ちですか？ サインイン' : 'アカウントをお持ちでない場合は こちら',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
