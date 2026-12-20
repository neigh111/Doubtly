//250710 shuya google official pass : A.i3$Ex$#R$gu_d~E4VEb
//もしあなたがこのプログラムを渡された場合，修正箇所（例：1行目から20行目など）を示し，修正部分だけ書き直したものを示してください．
//もしバックエンドに対しての修正が必要であるならば，そのコードをしゅつりょくしてください

import 'dart:io';
import 'dart:math';
import 'dart:convert';
import 'dart:async';

import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:uuid/uuid.dart';
import 'google_signin_button.dart';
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
import 'package:flutter_localizations/flutter_localizations.dart'; // この行を追加

// 修正箇所2: JavaScript APIバインディングの修正（26-58行目）
// 2. 定数クラスで現在のバージョンを管理
class AppConstants {
  static const int FALLBACK_TERMS_VERSION = 1;
  static const int FALLBACK_PRIVACY_VERSION = 1;
}

// 2. 管理者用サービスクラス
class AdminService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final AuthService _authService = AuthService();
  static final _functions = FirebaseFunctions.instance;
  // 初期管理者設定（開発時のみ）
  static Future<bool> setInitialAdmin(String secretKey) async {
    try {
      final callable = _functions.httpsCallable('setInitialAdmin');
      final result = await callable.call({'secretKey': secretKey});

      // トークンを更新
      await _authService.currentUser?.getIdToken(true);

      return result.data['success'] ?? false;
    } catch (e) {
      print('初期管理者設定エラー: $e');
      return false;
    }
  }

  static Future<bool> sendNotification({
    required String title,
    required String content,
    required String adminUserId,
    required bool isImportant,
    required String targetType,
    List<String>? targetUserIds,
  }) async {
    try {
      // 管理者のユーザー名を取得
      final adminDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(adminUserId)
          .get();

      final adminUsername = adminDoc.data()?['username'] ?? '管理者';

      return await NotificationServiceglobal.sendNotification(
        title: title,
        content: content,
        adminUserId: adminUserId,
        adminUsername: adminUsername,
        isImportant: isImportant,
        targetType: targetType,
        targetUserIds: targetUserIds,
      );
    } catch (e) {
      print('通知送信エラー: $e');
      return false;
    }
  }

  // 全ユーザー一覧を取得（特定ユーザー通知用）
  static Future<List<Map<String, dynamic>>> getAllUsers() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .orderBy('username')
          .get();

      return snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'uid': doc.id,
          'username': data['username'] ?? '名前なし',
          'email': data['email'] ?? '',
        };
      }).toList();
    } catch (e) {
      print('ユーザー一覧取得エラー: $e');
      return [];
    }
  }

  static Future<List<Map<String, dynamic>>> getInappropriateWords() async {
    return await InappropriateWordsService.getInappropriateWords();
  }

  static Future<bool> addInappropriateWord({
    required String word,
    required String adminUserId,
    String reason = '',
  }) async {
    return await InappropriateWordsService.addInappropriateWord(
      word: word,
      adminUserId: adminUserId,
      reason: reason,
    );
  }

  static Future<bool> removeInappropriateWord(String wordId) async {
    return await InappropriateWordsService.removeInappropriateWord(wordId);
  }

  static Future<bool> toggleInappropriateWord(
    String wordId,
    bool active,
  ) async {
    return await InappropriateWordsService.toggleInappropriateWord(
      wordId,
      active,
    );
  }

  // 論理削除された投稿を取得
  static Future<List<DeletedPost>> getDeletedPosts() async {
    try {
      final snapshot = await _firestore
          .collection('posts')
          .where('deleted', isEqualTo: true)
          .orderBy('deletedAt', descending: true)
          .get();

      List<DeletedPost> deletedPosts = [];

      for (final doc in snapshot.docs) {
        final data = doc.data();

        // ユーザー名を取得
        String? username;
        if (data['userId'] != null) {
          try {
            final userDoc = await _firestore
                .collection('users')
                .doc(data['userId'])
                .get();
            username = userDoc.data()?['username'];
          } catch (e) {
            print('ユーザー名取得エラー: $e');
          }
        }

        deletedPosts.add(
          DeletedPost(
            postId: doc.id,
            userId: data['userId'] ?? '',
            username: username,
            content: data['content'] ?? '',
            timestamp: data['timestamp'],
            deletedAt: data['deletedAt'],
            deletedBy: data['deletedBy'],
            deletionReason: data['deleteReason'],
          ),
        );
      }

      return deletedPosts;
    } catch (e) {
      print('論理削除投稿取得エラー: $e');
      return [];
    }
  }

  // 論理削除されたコメントを取得
  static Future<List<DeletedComment>> getDeletedComments() async {
    try {
      List<DeletedComment> deletedComments = [];

      // 全投稿を取得してコメントをチェック
      final postsSnapshot = await _firestore.collection('posts').get();

      for (final postDoc in postsSnapshot.docs) {
        final commentsSnapshot = await _firestore
            .collection('posts')
            .doc(postDoc.id)
            .collection('comments')
            .where('deleted', isEqualTo: true)
            .orderBy('deletedAt', descending: true)
            .get();

        for (final commentDoc in commentsSnapshot.docs) {
          final data = commentDoc.data();

          // ユーザー名を取得
          String? username;
          if (data['userId'] != null) {
            try {
              final userDoc = await _firestore
                  .collection('users')
                  .doc(data['userId'])
                  .get();
              username = userDoc.data()?['username'];
            } catch (e) {
              print('ユーザー名取得エラー: $e');
            }
          }

          deletedComments.add(
            DeletedComment(
              commentId: commentDoc.id,
              postId: postDoc.id,
              userId: data['userId'] ?? '',
              username: username,
              content: data['content'] ?? '',
              timestamp: data['timestamp'],
              deletedAt: data['deletedAt'],
              deletedBy: data['deletedBy'],
              deletionReason: data['deleteReason'],
            ),
          );
        }
      }

      // 削除日時でソート
      deletedComments.sort((a, b) {
        if (a.deletedAt == null && b.deletedAt == null) return 0;
        if (a.deletedAt == null) return 1;
        if (b.deletedAt == null) return -1;
        return b.deletedAt!.compareTo(a.deletedAt!);
      });

      return deletedComments;
    } catch (e) {
      print('論理削除コメント取得エラー: $e');
      return [];
    }
  }

  // 複数の投稿を完全削除
  static Future<bool> permanentlyDeletePosts(List<String> postIds) async {
    try {
      final batch = _firestore.batch();

      for (final postId in postIds) {
        // 投稿を完全削除
        final postRef = _firestore.collection('posts').doc(postId);
        batch.delete(postRef);

        // 関連する通報も削除
        final reportsSnapshot = await _firestore
            .collection('reports')
            .where('reportedPostId', isEqualTo: postId)
            .get();

        for (final reportDoc in reportsSnapshot.docs) {
          batch.delete(reportDoc.reference);
        }
      }

      await batch.commit();
      print('${postIds.length}件の投稿を完全削除しました');
      return true;
    } catch (e) {
      print('投稿完全削除エラー: $e');
      return false;
    }
  }

  // 複数のコメントを完全削除
  static Future<bool> permanentlyDeleteComments(List<String> commentIds) async {
    try {
      final batch = _firestore.batch();

      for (final commentId in commentIds) {
        // コメントを含む投稿を検索
        final postsSnapshot = await _firestore.collection('posts').get();

        for (final postDoc in postsSnapshot.docs) {
          final commentDoc = await _firestore
              .collection('posts')
              .doc(postDoc.id)
              .collection('comments')
              .doc(commentId)
              .get();

          if (commentDoc.exists) {
            // コメントを完全削除
            batch.delete(commentDoc.reference);

            // 関連する通報も削除
            final reportsSnapshot = await _firestore
                .collection('reports')
                .where('reportedCommentId', isEqualTo: commentId)
                .get();

            for (final reportDoc in reportsSnapshot.docs) {
              batch.delete(reportDoc.reference);
            }

            break; // 見つかったら次のコメントへ
          }
        }
      }

      await batch.commit();
      print('${commentIds.length}件のコメントを完全削除しました');
      return true;
    } catch (e) {
      print('コメント完全削除エラー: $e');
      return false;
    }
  }

  static Future<bool> logicalDeletePostWithNotification({
    required String postId,
    required String userId,
    required String adminUserId,
    required String message,
    required String reportId,
  }) async {
    try {
      // 投稿のdeletedフィールドをtrueに設定
      await FirebaseFirestore.instance.collection('posts').doc(postId).update({
        'deleted': true,
        'deletedAt': FieldValue.serverTimestamp(),
        'deletedBy': adminUserId,
        'deleteReason': message,
      });

      return true;
    } catch (e) {
      print('投稿の論理削除エラー: $e');
      return false;
    }
  }

  // コメントの論理削除
  static Future<bool> logicalDeleteCommentWithNotification({
    required String postId,
    required String commentId,
    required String userId,
    required String adminUserId,
    required String message,
    required String reportId,
  }) async {
    try {
      // コメントのdeletedフィールドをtrueに設定
      await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc(commentId)
          .update({
            'deleted': true,
            'deletedAt': FieldValue.serverTimestamp(),
            'deletedBy': adminUserId,
            'deleteReason': message,
          });

      return true;
    } catch (e) {
      print('コメントの論理削除エラー: $e');
      return false;
    }
  }

  static Future<Comment?> getCommentDetails(
    String postId,
    String commentId,
  ) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc(commentId)
          .get();

      if (!doc.exists) {
        return null;
      }

      return Comment.fromFirestore(doc, postId);
    } catch (e) {
      print('Error getting comment details: $e');
      return null;
    }
  }

  // コメントを削除し、ユーザーに通知を送信
  static Future<bool> deleteCommentWithNotification({
    required String postId,
    required String commentId,
    required String userId,
    required String adminUserId,
    required String message,
    required String reportId,
  }) async {
    try {
      final batch = FirebaseFirestore.instance.batch();

      // 1. コメントを削除
      final commentRef = FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc(commentId);
      batch.delete(commentRef);

      // 2. ユーザーに通知を送信
      final notificationRef = FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('notifications')
          .doc();

      batch.set(notificationRef, {
        'type': 'comment_deleted',
        'title': 'コメントが削除されました',
        'message': message,
        'postId': postId,
        'commentId': commentId,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
        'adminUserId': adminUserId,
      });

      // 3. 通報ステータスを更新
      final reportRef = FirebaseFirestore.instance
          .collection('reports')
          .doc(reportId);

      batch.update(reportRef, {
        'status': 'resolved',
        'resolvedAt': FieldValue.serverTimestamp(),
        'adminMessage': message,
        'adminUserId': adminUserId,
      });

      await batch.commit();

      print('Comment deleted successfully: $commentId');
      return true;
    } catch (e) {
      print('Error deleting comment: $e');
      return false;
    }
  }

  static Future<bool> processReport(String reportId, String postId) async {
    try {
      // 同じ投稿への通報数を確認
      final reportCount = await _getReportCountForPost(postId);

      // 閾値を超えた場合は自動論理削除
      const int AUTO_DELETE_THRESHOLD = 3; // 3回通報で自動論理削除

      if (reportCount >= AUTO_DELETE_THRESHOLD) {
        await _logicallyDeletePost(postId, '複数の通報により自動削除されました');

        // 関連する未処理の通報を自動処理済みに変更
        await _markRelatedReportsAsAutoProcessed(postId);

        return true;
      }

      return false;
    } catch (e) {
      print('通報処理エラー: $e');
      return false;
    }
  }

  // 投稿への通報数を取得
  static Future<int> _getReportCountForPost(String postId) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('reports')
        .where('reportedPostId', isEqualTo: postId)
        .where('status', isEqualTo: 'pending')
        .get();

    return snapshot.docs.length;
  }

  // 投稿を論理削除
  static Future<void> _logicallyDeletePost(String postId, String reason) async {
    await FirebaseFirestore.instance.collection('posts').doc(postId).update({
      'deleted': true,
    });
  }

  // 関連する通報を自動処理済みに変更
  static Future<void> _markRelatedReportsAsAutoProcessed(String postId) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('reports')
        .where('reportedPostId', isEqualTo: postId)
        .where('status', isEqualTo: 'pending')
        .get();

    final batch = FirebaseFirestore.instance.batch();

    for (final doc in snapshot.docs) {
      batch.update(doc.reference, {
        'status': 'auto_processed',
        'resolvedAt': Timestamp.now(),
        'adminMessage': '複数の通報により自動処理されました',
        'resolved': true,
      });
    }

    await batch.commit();
  }

  // 論理削除された投稿一覧を取得
  static Future<List<Post>> getLogicallyDeletedPosts() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('posts')
          .where('deleted', isEqualTo: true)
          .orderBy('timestamp', descending: true)
          .get();

      return snapshot.docs.map((doc) => Post.fromFirestore(doc)).toList();
    } catch (e) {
      print('論理削除投稿取得エラー: $e');
      return [];
    }
  }

  // 論理削除された投稿を完全削除
  static Future<bool> permanentlyDeletePost({
    required String postId,
    required String userId,
    required String adminUserId,
    required String message,
  }) async {
    try {
      final batch = FirebaseFirestore.instance.batch();

      // 投稿を完全削除
      final postRef = FirebaseFirestore.instance
          .collection('posts')
          .doc(postId);
      batch.delete(postRef);

      // ユーザーに通知
      final notificationRef = FirebaseFirestore.instance
          .collection('notifications')
          .doc();
      batch.set(notificationRef, {
        'userId': userId,
        'type': 'post_deleted',
        'title': '投稿が削除されました',
        'message': message,
        'timestamp': Timestamp.now(),
        'read': false,
        'adminUserId': adminUserId,
        'postId': postId,
      });

      // 関連する通報を解決済みに変更
      final reportsSnapshot = await FirebaseFirestore.instance
          .collection('reports')
          .where('reportedPostId', isEqualTo: postId)
          .get();

      for (final doc in reportsSnapshot.docs) {
        batch.update(doc.reference, {
          'status': 'resolved',
          'adminUserId': adminUserId,
          'adminMessage': message,
          'resolvedAt': Timestamp.now(),
          'resolved': true,
        });
      }

      await batch.commit();
      return true;
    } catch (e) {
      print('完全削除エラー: $e');
      return false;
    }
  }

  // 投稿を復旧
  static Future<bool> restorePost(String postId) async {
    try {
      await FirebaseFirestore.instance.collection('posts').doc(postId).update({
        'deleted': false,
      });

      // 関連する自動処理された通報を却下済みに変更
      final reportsSnapshot = await FirebaseFirestore.instance
          .collection('reports')
          .where('reportedPostId', isEqualTo: postId)
          .where('status', isEqualTo: 'auto_processed')
          .get();

      final batch = FirebaseFirestore.instance.batch();
      for (final doc in reportsSnapshot.docs) {
        batch.update(doc.reference, {
          'status': 'dismissed',
          'adminMessage': '投稿が復旧されたため却下されました',
        });
      }
      await batch.commit();

      return true;
    } catch (e) {
      print('投稿復旧エラー: $e');
      return false;
    }
  }

  // 他のユーザーに管理者権限を付与/削除
  static Future<bool> setAdminRole(String uid, bool isAdmin) async {
    try {
      final callable = _functions.httpsCallable('setAdminRole');
      final result = await callable.call({'uid': uid, 'isAdmin': isAdmin});

      return result.data['success'] ?? false;
    } catch (e) {
      print('権限設定エラー: $e');
      return false;
    }
  }

  // カスタムクレームから管理者権限をチェック
  static Future<bool> isAdmin() async {
    try {
      final user = _authService.currentUser;
      if (user == null) return false;

      // IDトークンを強制更新
      final idTokenResult = await user.getIdTokenResult(true);
      final claims = idTokenResult.claims;

      return claims?['admin'] == true || claims?['role'] == 'admin';
    } catch (e) {
      print('管理者権限チェックエラー: $e');
      return false;
    }
  }

  // 権限に基づくUI表示
  static Widget buildAdminWidget({
    required Widget adminWidget,
    required Widget userWidget,
  }) {
    return FutureBuilder<bool>(
      future: isAdmin(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const CircularProgressIndicator();
        }

        final isAdminUser = snapshot.data ?? false;
        return isAdminUser ? adminWidget : userWidget;
      },
    );
  }

  // 1. カスタムクレームから管理者権限をチェック
  static Future<bool> isAdminFromCustomClaims() async {
    try {
      final user = _authService.currentUser;
      if (user == null) return false;

      // IDトークンを取得してカスタムクレームを確認
      final idTokenResult = await user.getIdTokenResult();
      final claims = idTokenResult.claims;

      return claims?['admin'] == true || claims?['role'] == 'admin';
    } catch (e) {
      print('カスタムクレーム取得エラー: $e');
      return false;
    }
  }

  // 通報一覧を取得
  static Future<List<Report>> getReports({String status = 'all'}) async {
    try {
      Query query = FirebaseFirestore.instance.collection('reports');

      if (status != 'all') {
        query = query.where('status', isEqualTo: status);
      }

      query = query.orderBy('timestamp', descending: true);

      final snapshot = await query.get();

      return snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Report(
          reportId: doc.id,
          reportedPostId: data['reportedPostId'] ?? '',
          reportedCommentId: data['reportedCommentId'], // コメントIDを追加
          reportedUserId: data['reportedUserId'] ?? '',
          reporterUserId: data['reporterId'] ?? '',
          reason: data['reason'] ?? '',
          type: data['type'] ?? 'post', // デフォルトは投稿
          status: data['status'] ?? 'pending',
          timestamp: data['timestamp'] ?? Timestamp.now(),
          resolvedAt: data['resolvedAt'],
          adminMessage: data['adminMessage'],
          additionalInfo: data['additionalInfo'],
        );
      }).toList();
    } catch (e) {
      print('Error getting reports: $e');
      return [];
    }
  }

  static Future<bool> deletePostWithNotification({
    required String postId,
    required String userId,
    required String adminUserId,
    required String message,
    required String reportId,
  }) async {
    try {
      final batch = FirebaseFirestore.instance.batch();

      // 投稿を削除
      final postRef = FirebaseFirestore.instance
          .collection('posts')
          .doc(postId);
      batch.delete(postRef);

      // 通知を作成
      final notificationRef = FirebaseFirestore.instance
          .collection('notifications')
          .doc();
      batch.set(notificationRef, {
        'userId': userId,
        'type': 'post_deleted',
        'title': '投稿が削除されました',
        'message': message,
        'timestamp': Timestamp.now(),
        'read': false,
        'adminUserId': adminUserId,
        'postId': postId,
      });

      // 通報のステータスを更新
      final reportRef = FirebaseFirestore.instance
          .collection('reports')
          .doc(reportId);
      batch.update(reportRef, {
        'status': 'resolved',
        'adminUserId': adminUserId,
        'adminMessage': message,
        'resolvedAt': Timestamp.now(),
        'resolved': true,
      });

      await batch.commit();
      return true;
    } catch (e) {
      print('投稿削除エラー: $e');
      return false;
    }
  }

  // 通報を却下
  // その他のメソッドも同様に修正
  static Future<bool> dismissReport({
    required String reportId,
    required String adminUserId,
  }) async {
    try {
      await FirebaseFirestore.instance
          .collection('reports')
          .doc(reportId)
          .update({
            'status': 'dismissed',
            'adminUserId': adminUserId,
            'resolvedAt': Timestamp.now(),
            'resolved': true,
          });
      return true;
    } catch (e) {
      print('通報却下エラー: $e');
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> getAllBlockedUsers() async {
    try {
      final snapshot = await _firestore
          .collectionGroup('blockedUsers')
          .where('checked', isEqualTo: false)
          .orderBy('blocked_at', descending: true)
          .get();

      final List<Map<String, dynamic>> allBlockedUsers = [];

      for (final doc in snapshot.docs) {
        final blockerUid = doc.reference.parent.parent!.id;
        final blockedUsersSnapshot = await _firestore
            .collection('users')
            .doc(blockerUid)
            .collection('blockedUsers')
            .where('checked', isEqualTo: false) // deletedの代わりにchecked
            .get();

        for (final blockedDoc in blockedUsersSnapshot.docs) {
          final data = blockedDoc.data();

          // ブロックしたユーザーの情報を取得
          final blockerUserDoc = await _firestore
              .collection('users')
              .doc(blockerUid)
              .get();

          // ブロックされたユーザーの情報を取得
          final blockedUserDoc = await _firestore
              .collection('users')
              .doc(data['blocked_uid'])
              .get();

          allBlockedUsers.add({
            'blockId': blockedDoc.id,
            'blockerUid': blockerUid,
            'blockerUsername': blockerUserDoc.data()?['username'] ?? '不明なユーザー',
            'blockedUid': data['blocked_uid'],
            'blockedUsername': blockedUserDoc.data()?['username'] ?? '不明なユーザー',
            'blockedAt': data['blocked_at'], // フィールド名修正
            'reason': 'ユーザーブロック', // 理由は固定値
          });
        }
      }

      return allBlockedUsers;
    } catch (e) {
      print('ブロックユーザー取得エラー: $e');
      return [];
    }
  }

  // 修正: 現在のデータ構造に合わせたブロック単語取得
  static Future<List<Map<String, dynamic>>> getAllBlockedWords() async {
    try {
      final List<Map<String, dynamic>> allBlockedWords = [];

      // 全ユーザーのblockedWordsサブコレクションを取得
      final usersSnapshot = await _firestore.collection('users').get();

      for (final userDoc in usersSnapshot.docs) {
        final blockedWordsSnapshot = await _firestore
            .collection('users')
            .doc(userDoc.id)
            .collection('blockedWords')
            .where('checked', isEqualTo: false) // deletedの代わりにchecked
            .get();

        // ユーザー情報を取得
        final userData = userDoc.data();
        final username = userData['username'] ?? '不明なユーザー';

        for (final wordDoc in blockedWordsSnapshot.docs) {
          final data = wordDoc.data();

          allBlockedWords.add({
            'wordId': wordDoc.id,
            'userUid': userDoc.id,
            'username': username,
            'word': data['word'],
            'normalizedWord': data['normalized_word'],
            'blockedAt': data['blocked_at'], // フィールド名修正
          });
        }
      }

      return allBlockedWords;
    } catch (e) {
      print('ブロック単語取得エラー: $e');
      return [];
    }
  }

  // 投稿詳細取得メソッド（既存のPostモデルに合わせて調整）
  static Future<Post?> getPostDetails(String postId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .get();

      if (!doc.exists) {
        return null;
      }

      // 既存のPost.fromFirestoreメソッドを使用
      return Post.fromFirestore(doc);
    } catch (e) {
      print('投稿詳細取得エラー: $e');
      return null;
    }
  }

  // ユーザー詳細を取得
  static Future<Map<String, dynamic>?> getUserDetails(String userId) async {
    try {
      final doc = await _firestore.collection('users').doc(userId).get();
      if (doc.exists) {
        return doc.data();
      }
      return null;
    } catch (e) {
      print('ユーザー詳細取得エラー: $e');
      return null;
    }
  }
}

class ApiConfig {
  static String getBaseUrl() {
    if (kIsWeb) {
      // Web環境では現在のhostを使用することも可能
      return "http://localhost:3001";
    } else if (Platform.isAndroid) {
      return "http://10.0.2.2:3001";
    } else {
      return "http://localhost:3001";
    }
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  //await MobileAds.instance.initialize();
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: "AIzaSyDHd8nZPt17peeVPgWBPEkJJKsW87XAi7E",
      authDomain: "doubtsns-847ff.firebaseapp.com",
      projectId: "doubtsns-847ff",
      storageBucket: "doubtsns-847ff.appspot.com",
      messagingSenderId: "478374157112",
      appId: "1:478374157112:web:9f14a08cef6f08c9f47fcd",
    ),
  );
  // await firebase_auth.FirebaseAuth.instance.useAuthEmulator( 'localhost',9099,); // 開発時のみ、本番では削除
  runApp(const DoubtSNSApp());
}

// DoubtSNSAppクラス - メインアプリケーション
class DoubtSNSApp extends StatelessWidget {
  const DoubtSNSApp({super.key});

  @override
  Widget build(BuildContext context) {
    final AuthService _authService = AuthService();

    return MaterialApp(
      title: 'Doubtly',
      theme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.indigo,
        scaffoldBackgroundColor: const Color(0xFF0F1419),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1A202C),
          elevation: 0,
        ),
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ja', 'JP'), // 日本語
        Locale('en', 'US'), // 英語（フォールバック用）
      ],
      home: StreamBuilder<firebase_auth.User?>(
        stream: _authService.authStateChanges,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SplashScreen();
          } else if (snapshot.hasData) {
            // Firebase認証済みユーザーが存在する場合
            return AuthenticatedUserHandler(authService: _authService);
          } else {
            // 未認証の場合
            return LoginWrapper(authService: _authService);
          }
        },
      ),
    );
  }
}

// 認証済みユーザーの処理を分離したクラス
class AuthenticatedUserHandler extends StatefulWidget {
  final AuthService authService;

  const AuthenticatedUserHandler({super.key, required this.authService});

  @override
  State<AuthenticatedUserHandler> createState() =>
      _AuthenticatedUserHandlerState();
}

class _AuthenticatedUserHandlerState extends State<AuthenticatedUserHandler> {
  bool _isLoading = true;
  bool _showTermsScreen = false;
  bool _showBirthdayScreen = false;
  User? _currentUser;

  @override
  void initState() {
    super.initState();
    _handleAuthenticatedUser();
  }

  Future<void> _handleAuthenticatedUser() async {
    try {
      final firebaseUser = firebase_auth.FirebaseAuth.instance.currentUser;
      if (firebaseUser == null) {
        setState(() {
          _isLoading = false;
        });
        return;
      }

      // 利用規約同意状態をチェック（更新された方法を使用）
      final needsAgreement = await widget.authService.needsTermsAgreement(
        firebaseUser.uid,
      );

      if (!needsAgreement) {
        // 既に同意済みの場合、ユーザー情報を取得してメイン画面へ
        final user = await widget.authService.getCurrentUser();
        if (user != null && mounted) {
          setState(() {
            _currentUser = user;
            _isLoading = false;
          });
          return;
        }
      }

      // 未同意または更新が必要な場合、利用規約画面を表示
      if (mounted) {
        setState(() {
          _showTermsScreen = true;
          _isLoading = false;
        });
      }

      final hasBirthday = await widget.authService.hasBirthdayRegistered(
        firebaseUser.uid,
      );

      if (!hasBirthday) {
        // 生年月日未登録の場合、生年月日登録画面を表示
        if (mounted) {
          setState(() {
            _showBirthdayScreen = true;
            _isLoading = false;
          });
        }
        return;
      }

      final user = await widget.authService.getCurrentUser();
      if (user != null && mounted) {
        // 年齢チェック（念のため）
        if (user.birthday != null &&
            !widget.authService.isUserAgeValid(user.birthday)) {
          // 13歳未満の場合はサインアウト
          await _handleAgeRestrictionViolation();
          return;
        }

        setState(() {
          _currentUser = user;
          _isLoading = false;
        });
      }
    } catch (e) {
      print('認証済みユーザー処理エラー: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleTermsAccept() async {
    try {
      final firebaseUser = firebase_auth.FirebaseAuth.instance.currentUser;
      if (firebaseUser != null) {
        // 利用規約同意状態を更新
        await widget.authService.setTermsAccepted(firebaseUser.uid);

        // ユーザー情報を取得
        final user = await widget.authService.getCurrentUser();
        if (user != null && mounted) {
          setState(() {
            _currentUser = user;
            _showTermsScreen = false;
          });
        }
      }
    } catch (e) {
      debugPrint('利用規約同意処理エラー: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('エラーが発生しました: $e')));
      }
    }
  }

  Future<void> _handleBirthdayRegistrationComplete() async {
    try {
      // 生年月日登録完了後、ユーザー情報を再取得してメイン画面へ
      final user = await widget.authService.getCurrentUser();
      if (user != null && mounted) {
        // 年齢チェック
        if (user.birthday != null &&
            !widget.authService.isUserAgeValid(user.birthday)) {
          // 13歳未満の場合はサインアウト
          await _handleAgeRestrictionViolation();
          return;
        }

        setState(() {
          _currentUser = user;
          _showBirthdayScreen = false;
        });
      }
    } catch (e) {
      debugPrint('生年月日登録完了処理エラー: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('エラーが発生しました: $e')));
      }
    }
  }

  Future<void> _handleAgeRestrictionViolation() async {
    try {
      // 年齢制限違反の場合、アカウントを削除してサインアウト
      // まずサインアウト
      await firebase_auth.FirebaseAuth.instance.signOut();

      // アプリ終了（プラットフォーム依存の処理が必要な場合）
      // SystemNavigator.pop(); // 必要に応じて
    } catch (e) {
      debugPrint('年齢制限処理エラー: $e');
      // エラーが発生してもサインアウトは実行
      await firebase_auth.FirebaseAuth.instance.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const SplashScreen();
    }

    if (_showTermsScreen) {
      return TermsPrivacyScreen(
        onAgree: _handleTermsAccept,
        onDecline: _handleTermsDecline,
      );
    }

    if (_showBirthdayScreen) {
      return BirthdayRegistrationScreen(
        authService: widget.authService,
        onRegistrationComplete: _handleBirthdayRegistrationComplete,
        onAgeRestrictionViolation: _handleAgeRestrictionViolation,
      );
    }

    if (_currentUser != null) {
      return DoubtSNSHomePage(initialUser: _currentUser!);
    }

    // フォールバック: 何らかの理由でユーザー情報が取得できない場合
    return LoginWrapper(authService: widget.authService);
  }

  Future<void> _handleTermsDecline() async {
    try {
      // サインアウトして最初の画面に戻る
      await firebase_auth.FirebaseAuth.instance.signOut();
      // この時点でStreamBuilderが自動的に未認証状態を検知してLoginWrapperに戻る
    } catch (e) {
      debugPrint('サインアウトエラー: $e');
    }
  }
}

class AuthService {
  final firebase_auth.FirebaseAuth _auth = firebase_auth.FirebaseAuth.instance;
  final Uuid _uuid = const Uuid(); // UUID生成用（constを追加）
  Map<String, int>? _cachedVersions;
  DateTime? _cacheTime;
  static const Duration CACHE_DURATION = Duration(hours: 1);

  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: ['email', 'profile']);
  Future<void> updateUserBirthday(DateTime birthday) async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        throw Exception('ユーザーが認証されていません');
      }

      await _firestore.collection('users').doc(user.uid).update({
        'birthday': Timestamp.fromDate(birthday),
        'updated_at': FieldValue.serverTimestamp(),
      });

      debugPrint('生年月日を更新しました: ${birthday.toIso8601String()}');
    } catch (e) {
      debugPrint('生年月日更新エラー: $e');
      rethrow;
    }
  }

  /// ユーザーが13歳以上かチェック
  bool isUserAgeValid(DateTime? birthday) {
    if (birthday == null) return false;

    final today = DateTime.now();
    final age = today.year - birthday.year;
    final hasHadBirthdayThisYear =
        today.month > birthday.month ||
        (today.month == birthday.month && today.day >= birthday.day);

    final actualAge = hasHadBirthdayThisYear ? age : age - 1;
    return actualAge >= 13;
  }

  /// ユーザーの年齢を計算
  int calculateUserAge(DateTime birthday) {
    final today = DateTime.now();
    final age = today.year - birthday.year;
    final hasHadBirthdayThisYear =
        today.month > birthday.month ||
        (today.month == birthday.month && today.day >= birthday.day);

    return hasHadBirthdayThisYear ? age : age - 1;
  }

  /// 生年月日が登録されているかチェック
  Future<bool> hasBirthdayRegistered(String firebaseUid) async {
    try {
      final doc = await _firestore.collection('users').doc(firebaseUid).get();

      if (!doc.exists) return false;

      final data = doc.data()!;
      return data['birthday'] != null;
    } catch (e) {
      debugPrint('生年月日登録確認エラー: $e');
      return false;
    }
  }

  Future<User?> getCurrentUserFromFirebase(String firebaseUid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(firebaseUid)
          .get();

      if (doc.exists && doc.data() != null) {
        final userData = doc.data()!;
        return User.fromJson({...userData, 'firebase_uid': firebaseUid});
      }
      return null;
    } catch (e) {
      print('Firebaseからユーザーデータ取得エラー: $e');
      return null;
    }
  }

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  // 認証状態の変更を監視
  Stream<firebase_auth.User?> get authStateChanges => _auth.authStateChanges();
  firebase_auth.User? get currentUser => _auth.currentUser;
  // ユーザーのチュートリアル完了状態を取得
  Future<bool> getUserTutorialStatus(String firebaseUid) async {
    try {
      final doc = await _firestore.collection('users').doc(firebaseUid).get();

      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        return data['hasSeenTutorial'] ?? false;
      }
      return false;
    } catch (e) {
      print('チュートリアル状態取得エラー: $e');
      return false;
    }
  }

  Future<Map<String, int>> getLatestVersionsWithCache() async {
    // キャッシュが有効な場合はキャッシュを返す
    if (_cachedVersions != null &&
        _cacheTime != null &&
        DateTime.now().difference(_cacheTime!) < CACHE_DURATION) {
      return _cachedVersions!;
    }

    try {
      final FirebaseFirestore firestore = FirebaseFirestore.instance;

      final results = await Future.wait([
        firestore.collection('legal_documents').doc('terms').get(),
        firestore.collection('legal_documents').doc('privacy').get(),
      ]);

      final termsDoc = results[0];
      final privacyDoc = results[1];

      final versions = {
        'terms': termsDoc.exists
            ? (termsDoc.data()?['version'] as int? ??
                  AppConstants.FALLBACK_TERMS_VERSION)
            : AppConstants.FALLBACK_TERMS_VERSION,
        'privacy': privacyDoc.exists
            ? (privacyDoc.data()?['version'] as int? ??
                  AppConstants.FALLBACK_PRIVACY_VERSION)
            : AppConstants.FALLBACK_PRIVACY_VERSION,
      };

      // キャッシュを更新
      _cachedVersions = versions;
      _cacheTime = DateTime.now();

      return versions;
    } catch (e) {
      print('最新バージョン取得エラー: $e');
      // エラー時はフォールバック値を返す
      return {
        'terms': AppConstants.FALLBACK_TERMS_VERSION,
        'privacy': AppConstants.FALLBACK_PRIVACY_VERSION,
      };
    }
  }

  // 改良された同意チェック（エラーハンドリング強化）
  Future<bool> needsTermsAgreement(String firebaseUid) async {
    try {
      // タイムアウトを設定してネットワークエラーに対応
      final results = await Future.wait([
        getLatestVersionsWithCache(),
        FirebaseFirestore.instance.collection('users').doc(firebaseUid).get(),
      ]).timeout(Duration(seconds: 10));

      final latestVersions = results[0] as Map<String, int>;
      final userDoc = results[1] as DocumentSnapshot;

      if (!userDoc.exists) return true;

      final userData = userDoc.data() as Map<String, dynamic>;
      final userTermsVersion = userData['terms_version'] as int?;
      final userPrivacyVersion = userData['privacy_version'] as int?;

      return userTermsVersion == null ||
          userPrivacyVersion == null ||
          userTermsVersion < latestVersions['terms']! ||
          userPrivacyVersion < latestVersions['privacy']!;
    } catch (e) {
      print('同意状態チェックエラー: $e');
      return true;
    }
  }

  // 利用規約・プライバシーポリシーへの同意を記録（新規追加）
  Future<void> recordTermsAgreement(String firebaseUid) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(firebaseUid)
          .update({
            'terms_version': AppConstants.FALLBACK_TERMS_VERSION,
            'privacy_version': AppConstants.FALLBACK_PRIVACY_VERSION,
            'terms_agreed_at': FieldValue.serverTimestamp(),
            'updated_at': FieldValue.serverTimestamp(),
          });
    } catch (e) {
      print('同意記録エラー: $e');
      throw e;
    }
  }

  // ユーザーのチュートリアル完了状態を更新
  Future<void> updateTutorialStatus(
    String firebaseUid,
    bool hasSeenTutorial,
  ) async {
    try {
      await _firestore.collection('users').doc(firebaseUid).update({
        'hasSeenTutorial': hasSeenTutorial,
        'updated_at': Timestamp.fromDate(DateTime.now()),
      });
    } catch (e) {
      print('チュートリアル状態更新エラー: $e');
      throw e;
    }
  }

  Future<List<String>> getFollowersList(String userUid) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userUid)
          .collection('followers')
          .get();

      return snapshot.docs.map((doc) => doc.id).toList();
    } catch (e) {
      print('フォロワーリスト取得エラー: $e');
      return [];
    }
  }

  Future<List<String>> getFollowingList(String userUid) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userUid)
          .collection('following')
          .get();

      return snapshot.docs.map((doc) => doc.id).toList();
    } catch (e) {
      print('フォロー中リスト取得エラー: $e');
      return [];
    }
  }

  // 既存のhasAcceptedTermsメソッドを更新
  Future<bool> hasAcceptedTerms(String firebaseUid) async {
    // 新しいバージョン管理システムを使用
    final needsAgreement = await needsTermsAgreement(firebaseUid);
    return !needsAgreement;
  }

  // 既存のsetTermsAcceptedメソッドを更新
  Future<void> setTermsAccepted(String firebaseUid) async {
    try {
      // 新しいバージョン管理システムを使用
      await recordTermsAgreement(firebaseUid);

      // 既存のフィールドも互換性のために更新
      await FirebaseFirestore.instance
          .collection('users')
          .doc(firebaseUid)
          .update({'hasAcceptedTerms': true});
    } catch (e) {
      print('利用規約同意状態更新エラー: $e');
      rethrow;
    }
  }

  // Web用のGoogle認証後処理メソッド
  Future<User?> handleWebGoogleSignInComplete() async {
    try {
      final firebaseUser = _auth.currentUser;
      if (firebaseUser == null) {
        debugPrint('Firebase user not found after Google Sign-In');
        return null;
      }

      // ユーザーデータを作成または取得
      return await _createOrGetUserData(firebaseUser);
    } catch (e) {
      debugPrint('Web Google Sign-In completion error: $e');
      return null;
    }
  }

  Future<firebase_auth.UserCredential?> signInWithGoogle() async {
    try {
      if (kIsWeb) {
        // Web環境ではこのメソッドは直接呼び出されず、GoogleSignInButton経由でFirebase認証が行われるため、
        // ここではnullを返すか、エラーをスローするのが適切です。
        // GoogleSignInButtonのonSignInCompleteコールバックで後続処理を行うため、
        // ここでの処理は不要です。
        debugPrint('Web環境ではGoogleSignInButtonウィジェットを使用してください。');
        return null;
      } else {
        // モバイル環境
        final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
        if (googleUser == null) return null;

        final GoogleSignInAuthentication googleAuth =
            await googleUser.authentication;
        final credential = firebase_auth.GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        return await _auth.signInWithCredential(credential);
      }
    } catch (e) {
      debugPrint('Google Sign-In Error: $e'); // print を debugPrint に変更
      return null;
    }
  }

  Future<int> _generateUserId() async {
    return await _firestore.runTransaction<int>((transaction) async {
      final counterRef = _firestore.collection('counters').doc('user_counter');
      final counterDoc = await transaction.get(counterRef);

      int newUserId;
      if (counterDoc.exists) {
        final currentCount = counterDoc.data()?['count'] ?? 0;
        newUserId = currentCount + 1;
        transaction.update(counterRef, {'count': newUserId});
      } else {
        newUserId = 1;
        transaction.set(counterRef, {'count': newUserId});
      }

      return newUserId;
    });
  }

  // UUID v4を使用（実質的に重複の心配なし）
  String _generateAnonymousIdWithUUID() {
    return _uuid.v4();
  }

  // 元のメソッドを更新
  Future<User> _createOrGetUserData(firebase_auth.User firebaseUser) async {
    final userDoc = await _firestore
        .collection('users')
        .doc(firebaseUser.uid)
        .get();

    if (!userDoc.exists) {
      final newUserId = await _generateUserId();

      // 推奨：UUIDを使用（最も確実）
      final anonymousId = _generateAnonymousIdWithUUID();

      // または、重複チェック付きカスタムID
      // final anonymousId = await _generateUniqueAnonymousId();

      // または、タイムスタンプベース
      // final anonymousId = _generateAnonymousIdWithTimestamp();

      final now = DateTime.now();
      final trialEndDate = now.add(Duration(days: 14));

      final userData = {
        'user_id': newUserId,
        'firebase_uid': firebaseUser.uid,
        'email': firebaseUser.email ?? 'no-email@example.com',
        'username': firebaseUser.displayName ?? '名無しユーザー',
        'photo_url': '',
        'anonymous_id': anonymousId,
        'hasSeenTutorial': false,
        'bio': '',
        'birthday': null,
        'created_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
        'subscription': null,
        'trial_end_date': Timestamp.fromDate(trialEndDate),
      };

      await _firestore.collection('users').doc(firebaseUser.uid).set(userData);

      return User(
        userId: newUserId,
        firebaseUid: firebaseUser.uid,
        email: firebaseUser.email ?? 'no-email@example.com',
        username: firebaseUser.displayName ?? '名無しユーザー',
        photoURL: firebaseUser.photoURL ?? '',
        anonymousId: anonymousId,
        bio: '',
        createdAt: now,
        updatedAt: now,
        hasSeenTutorial: false,
        subscription: null,
        trialEndDate: trialEndDate,
      );
    } else {
      // 既存ユーザーの処理は変更なし
      final data = userDoc.data()!;
      return User(
        userId: data['user_id'],
        firebaseUid: data['firebase_uid'],
        email: data['email'],
        username: data['username'],
        photoURL: data['photo_url'],
        anonymousId: data['anonymous_id'],
        bio: data['bio'],
        createdAt: _timestampToDateTime(data['created_at']),
        updatedAt: _timestampToDateTime(data['updated_at']),
        subscription: data['subscription'] != null
            ? Subscription.fromJson(
                data['subscription'] as Map<String, dynamic>,
              )
            : null,
        trialEndDate: data['trial_end_date'] != null
            ? _timestampToDateTime(data['trial_end_date'])
            : null,
      );
    }
  }

  Future<List<String>> getFollowingUids(String firebaseUid) async {
    final snapshot = await _firestore
        .collection('users')
        .doc(firebaseUid)
        .collection('following')
        .get();
    final followingUids = snapshot.docs.map((doc) => doc.id).toList();

    // 自分自身のUIDを追加
    followingUids.add(firebaseUid);

    return followingUids;
  }

  // 匿名サインインとユーザー情報取得を一度に行う
  Future<User?> signInAnonymouslyAndGetUser() async {
    try {
      final userCredential = await signInAnonymously();
      if (userCredential?.user != null) {
        return await _createOrGetUserData(userCredential!.user!);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // サブスクリプション作成時のヘルパー関数
  Future<void> createSubscriptionForUser(
    String firebaseUid,
    Subscription subscription,
  ) async {
    await _firestore.collection('users').doc(firebaseUid).update({
      'subscription': subscription.toJson(),
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  // サブスクリプション削除時のヘルパー関数
  Future<void> cancelSubscriptionForUser(String firebaseUid) async {
    final userDoc = await _firestore.collection('users').doc(firebaseUid).get();

    if (userDoc.exists) {
      final data = userDoc.data()!;
      final currentSubscription = data['subscription'];

      if (currentSubscription != null) {
        final subscription = Subscription.fromJson(
          currentSubscription as Map<String, dynamic>,
        );
        final canceledSubscription = subscription.copyWith(
          status: SubscriptionStatus.canceled,
          canceledAt: DateTime.now(),
        );

        await _firestore.collection('users').doc(firebaseUid).update({
          'subscription': canceledSubscription.toJson(),
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    }
  }

  DateTime _timestampToDateTime(dynamic timestamp) {
    if (timestamp == null) return DateTime.now();

    if (timestamp is Timestamp) {
      return timestamp.toDate();
    } else if (timestamp is String) {
      return DateTime.parse(timestamp);
    } else {
      return DateTime.now();
    }
  }

  // 現在のユーザー情報を取得
  Future<User?> getCurrentUser() async {
    final firebaseUser = _auth.currentUser;
    if (firebaseUser == null) return null;

    return await _createOrGetUserData(firebaseUser);
  }

  // ===== 既存メソッドの改良 =====
  Future<firebase_auth.UserCredential?> signInWithEmailAndPassword(
    String email,
    String password,
  ) async {
    try {
      return await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } catch (e) {
      debugPrint('Email Sign In Error: $e');
      rethrow; // エラーを呼び出し元に伝播
    }
  }

  // ===== 新規追加: パスワードリセット =====
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } catch (e) {
      debugPrint('Password Reset Error: $e');
      rethrow;
    }
  }

  // ===== 新規追加: メール確認状態チェック =====
  bool get isEmailVerified => _auth.currentUser?.emailVerified ?? false;

  // ===== 新規追加: メール確認送信 =====
  Future<void> sendEmailVerification() async {
    try {
      await _auth.currentUser?.sendEmailVerification();
    } catch (e) {
      debugPrint('Send Email Verification Error: $e');
      rethrow;
    }
  }

  // ===== 新規追加: Appleサインイン =====
  Future<firebase_auth.UserCredential?> signInWithApple() async {
    try {
      // Apple Sign Inが利用可能かチェック
      if (!await SignInWithApple.isAvailable()) {
        debugPrint('Apple Sign In is not available on this device');
        return null;
      }

      // Apple認証リクエスト
      final appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );

      // Firebase認証用のクレデンシャル作成
      final oauthCredential = firebase_auth.OAuthProvider("apple.com")
          .credential(
            idToken: appleCredential.identityToken,
            accessToken: appleCredential.authorizationCode,
          );

      // Firebaseにサインイン
      final userCredential = await _auth.signInWithCredential(oauthCredential);

      // 初回サインインの場合、表示名を設定
      if (userCredential.user != null &&
          userCredential.additionalUserInfo?.isNewUser == true) {
        String displayName = 'Apple User';
        if (appleCredential.givenName != null &&
            appleCredential.familyName != null) {
          displayName =
              '${appleCredential.givenName} ${appleCredential.familyName}';
        }
        await userCredential.user!.updateDisplayName(displayName);
      }

      return userCredential;
    } catch (e) {
      debugPrint('Apple Sign-In Error: $e');
      return null;
    }
  }

  // ===== 新規追加: メールアドレス・パスワードサインアップ =====
  Future<firebase_auth.UserCredential?> signUpWithEmailAndPassword(
    String email,
    String password,
    String username,
  ) async {
    try {
      // アカウント作成
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // 表示名を設定
      await credential.user?.updateDisplayName(username);

      // メール確認を送信
      await credential.user?.sendEmailVerification();

      return credential;
    } catch (e) {
      debugPrint('Email Sign Up Error: $e');
      rethrow; // エラーを呼び出し元に伝播
    }
  }

  // 匿名サインイン
  Future<firebase_auth.UserCredential?> signInAnonymously() async {
    try {
      return await _auth.signInAnonymously();
    } catch (e, stackTrace) {
      print('Anonymous Sign In Error: $e');
      print(stackTrace);
      return null;
    }
  }

  // サインアウト
  Future<void> signOut() async {
    try {
      await _googleSignIn.disconnect(); // 追加：完全に切断
      await _googleSignIn.signOut();
      await _auth.signOut();
      print('[DEBUG] Sign out completed successfully');
    } catch (e) {
      print('[ERROR] Sign out failed: $e');
      // エラーが発生してもFirebase Authからはサインアウト
      await _auth.signOut();
    }
  }

  Future<void> updateProfile({String? username, String? photoURL}) async {
    final user = _auth.currentUser;
    if (user != null) {
      await user.updateDisplayName(username);
      await user.updatePhotoURL(photoURL);

      /*
      // Firestoreのユーザー情報も更新
      await _firestore.collection('users').doc(user.firebaseUid).update({
        'username': username ?? user.displayName,
        'photo_url': photoURL ?? user.photoURL,
        'updated_at': FieldValue.serverTimestamp(),
      });

      */
    }
  }

  // ユーザー情報をFirestoreで更新
  Future<void> updateUserData(User user) async {
    await _firestore.collection('users').doc(user.firebaseUid).update({
      'email': user.email,
      'username': user.username,
      'photo_url': user.photoURL,
      'updated_at': FieldValue.serverTimestamp(),
      'bio': user.bio,
    });
  }

  // フォロー
  Future<void> followUser(String currentUid, String targetUid) async {
    await _firestore
        .collection('users')
        .doc(currentUid)
        .collection('following')
        .doc(targetUid)
        .set({'followed_at': FieldValue.serverTimestamp()});
    await _firestore
        .collection('users')
        .doc(targetUid)
        .collection('followers')
        .doc(currentUid)
        .set({'followed_at': FieldValue.serverTimestamp()});
  }

  // フォロー解除
  Future<void> unfollowUser(String currentUid, String targetUid) async {
    await _firestore
        .collection('users')
        .doc(currentUid)
        .collection('following')
        .doc(targetUid)
        .delete();
    await _firestore
        .collection('users')
        .doc(targetUid)
        .collection('followers')
        .doc(currentUid)
        .delete();
  }

  // フォローしているか確認
  Future<bool> isFollowing(String currentUid, String targetUid) async {
    final doc = await _firestore
        .collection('users')
        .doc(currentUid)
        .collection('following')
        .doc(targetUid)
        .get();
    return doc.exists;
  }

  // フォロー数・フォロワー数を取得
  Future<int> getFollowingCount(String uid) async {
    final snapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('following')
        .get();
    return snapshot.docs.length;
  }

  Future<int> getFollowerCount(String uid) async {
    final snapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('followers')
        .get();
    return snapshot.docs.length;
  }

  // アカウント削除メソッド（論理削除対応）
  Future<bool> deleteAccount() async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        debugPrint('削除対象のユーザーが見つかりません');
        return false;
      }

      final uid = user.uid;

      // Firestoreでユーザーデータを論理削除
      await _logicalDeleteUserDataFromFirestore(uid);

      // Firebase Authenticationからアカウントを削除（物理削除）
      // 注：認証情報は論理削除できないため物理削除
      await user.delete();

      debugPrint('アカウント削除が完了しました');
      return true;
    } on firebase_auth.FirebaseAuthException catch (e) {
      debugPrint('Firebase Auth削除エラー: ${e.code} - ${e.message}');

      // 再認証が必要な場合
      if (e.code == 'requires-recent-login') {
        debugPrint('再認証が必要です');
        return false;
      }

      rethrow;
    } catch (e) {
      debugPrint('アカウント削除エラー: $e');
      return false;
    }
  }

  // Firestoreでユーザー関連データを論理削除
  Future<void> _logicalDeleteUserDataFromFirestore(String uid) async {
    try {
      final batch = _firestore.batch();
      final now = FieldValue.serverTimestamp();

      // ユーザーの基本情報を論理削除（個人情報を匿名化）
      final userRef = _firestore.collection('users').doc(uid);
      batch.update(userRef, {
        'deleted': true,
        'deleted_at': now,
        'updated_at': now,
        // 個人情報の匿名化
        'email': 'deleted-${uid.substring(0, 8)}@deleted.local',
        'username': '削除されたユーザー',
        'bio': '',
        'photoURL': null,
        // フォロー関連の無効化
        'followerCount': 0,
        'followingCount': 0,
      });

      // フォロワーコレクションを論理削除
      final followersSnapshot = await _firestore
          .collection('users')
          .doc(uid)
          .collection('followers')
          .get();

      for (var doc in followersSnapshot.docs) {
        batch.update(doc.reference, {'deleted': true, 'deleted_at': now});
      }

      // フォローコレクションを論理削除
      final followingSnapshot = await _firestore
          .collection('users')
          .doc(uid)
          .collection('following')
          .get();

      for (var doc in followingSnapshot.docs) {
        batch.update(doc.reference, {'deleted': true, 'deleted_at': now});
      }

      // 他のユーザーのフォロー/フォロワーリストでこのユーザーを論理削除
      await _logicalDeleteUserFromOthersFollowLists(uid);

      // ユーザーの投稿を論理削除
      await _logicalDeleteUserPosts(uid);

      // ユーザーのコメントを論理削除
      await _logicalDeleteUserComments(uid);

      await _logicalDeleteBlockedWords(uid);
      // バッチ実行
      await batch.commit();

      debugPrint('Firestoreでユーザーデータを論理削除しました');
    } catch (e) {
      debugPrint('Firestoreデータ論理削除エラー: $e');
      rethrow;
    }
  }

  // 他のユーザーのフォロー/フォロワーリストから論理削除
  Future<void> _logicalDeleteUserFromOthersFollowLists(
    String deletedUid,
  ) async {
    try {
      final batch = _firestore.batch();
      final now = FieldValue.serverTimestamp();

      // 削除されるユーザーをフォローしている全ユーザーを検索
      final followersQuery = await _firestore
          .collectionGroup('following')
          .where('followingUid', isEqualTo: deletedUid)
          .where('deleted', isEqualTo: false) // 削除されていないフォロー関係のみ
          .get();

      for (var doc in followersQuery.docs) {
        // フォロー関係を論理削除
        batch.update(doc.reference, {'deleted': true, 'deleted_at': now});

        // フォローしているユーザーのフォロー数を減らす
        final followerUserRef = _firestore
            .collection('users')
            .doc(doc.reference.parent.parent!.id);
        batch.update(followerUserRef, {
          'followingCount': FieldValue.increment(-1),
          'updated_at': now,
        });
      }

      // 削除されるユーザーのフォロワーを検索
      final followingQuery = await _firestore
          .collectionGroup('followers')
          .where('followerUid', isEqualTo: deletedUid)
          .where('deleted', isEqualTo: false) // 削除されていないフォロー関係のみ
          .get();

      for (var doc in followingQuery.docs) {
        // フォロワー関係を論理削除
        batch.update(doc.reference, {'deleted': true, 'deleted_at': now});

        // フォローされているユーザーのフォロワー数を減らす
        final followingUserRef = _firestore
            .collection('users')
            .doc(doc.reference.parent.parent!.id);
        batch.update(followingUserRef, {
          'followerCount': FieldValue.increment(-1),
          'updated_at': now,
        });
      }

      await batch.commit();
      debugPrint('他のユーザーのフォロー関係を論理削除しました');
    } catch (e) {
      debugPrint('フォロー関係論理削除エラー: $e');
      rethrow;
    }
  }

  // ユーザーの投稿を論理削除
  Future<void> _logicalDeleteUserPosts(String uid) async {
    try {
      final batch = _firestore.batch();
      final now = FieldValue.serverTimestamp();

      // 削除されていないユーザーの投稿を取得
      final postsSnapshot = await _firestore
          .collection('posts')
          .where('firebase_uid', isEqualTo: uid)
          .where('deleted', isEqualTo: false)
          .get();

      for (var doc in postsSnapshot.docs) {
        // 投稿を論理削除
        batch.update(doc.reference, {
          'deleted': true,
          'deleted_at': now,
          'updated_at': now,
          // 投稿者情報の匿名化
          'username': '削除されたユーザー',
          'photoURL': null,
        });

        // 投稿のコメントも論理削除
        final commentsSnapshot = await doc.reference
            .collection('comments')
            .where('deleted', isEqualTo: false)
            .get();

        for (var commentDoc in commentsSnapshot.docs) {
          final commentData = commentDoc.data();

          // 削除されるユーザーのコメントのみ論理削除
          if (commentData['firebaseUid'] == uid) {
            batch.update(commentDoc.reference, {
              'deleted': true,
              'deleted_at': now,
              'username': '削除されたユーザー',
              'content': '', // コンテンツを空にする
            });
          }
        }
      }

      await batch.commit();
      debugPrint('ユーザーの投稿を論理削除しました');
    } catch (e) {
      debugPrint('投稿論理削除エラー: $e');
      rethrow;
    }
  }

  // ユーザーのコメントを論理削除（他のユーザーの投稿へのコメント）
  Future<void> _logicalDeleteUserComments(String uid) async {
    try {
      final batch = _firestore.batch();
      final now = FieldValue.serverTimestamp();

      // collectionGroupクエリで全ての投稿からこのユーザーのコメントを検索
      final commentsSnapshot = await _firestore
          .collectionGroup('comments')
          .where('firebaseUid', isEqualTo: uid)
          .where('deleted', isEqualTo: false)
          .get();

      for (var doc in commentsSnapshot.docs) {
        batch.update(doc.reference, {
          'deleted': true,
          'deleted_at': now,
          'username': '削除されたユーザー',
          'content': '', // コンテンツを空にする
        });

        // 投稿のコメント数を減らす
        final postRef = doc.reference.parent.parent!;
        batch.update(postRef, {
          'comments': FieldValue.increment(-1),
          'updated_at': now,
        });
      }

      await batch.commit();
      debugPrint('ユーザーのコメントを論理削除しました');
    } catch (e) {
      debugPrint('コメント論理削除エラー: $e');
      rethrow;
    }
  }

  // データ復旧メソッド（管理者用・オプション）
  Future<bool> restoreUserAccount(String uid) async {
    try {
      final batch = _firestore.batch();
      final now = FieldValue.serverTimestamp();

      // ユーザーデータの復旧
      final userRef = _firestore.collection('users').doc(uid);
      final userSnapshot = await userRef.get();

      if (!userSnapshot.exists || userSnapshot.data()?['deleted'] != true) {
        debugPrint('復旧対象のユーザーが見つかりません');
        return false;
      }

      batch.update(userRef, {
        'deleted': false,
        'deleted_at': null,
        'updated_at': now,
      });

      // 投稿の復旧
      final postsSnapshot = await _firestore
          .collection('posts')
          .where('firebase_uid', isEqualTo: uid)
          .where('deleted', isEqualTo: true)
          .get();

      for (var doc in postsSnapshot.docs) {
        batch.update(doc.reference, {
          'deleted': false,
          'deleted_at': null,
          'updated_at': now,
        });
      }

      // コメントの復旧
      final commentsSnapshot = await _firestore
          .collectionGroup('comments')
          .where('firebaseUid', isEqualTo: uid)
          .where('deleted', isEqualTo: true)
          .get();

      for (var doc in commentsSnapshot.docs) {
        batch.update(doc.reference, {'deleted': false, 'deleted_at': null});

        // 投稿のコメント数を増やす
        final postRef = doc.reference.parent.parent!;
        batch.update(postRef, {
          'comments': FieldValue.increment(1),
          'updated_at': now,
        });
      }

      await batch.commit();
      debugPrint('ユーザーアカウントを復旧しました');
      return true;
    } catch (e) {
      debugPrint('アカウント復旧エラー: $e');
      return false;
    }
  }

  // 完全削除メソッド（管理者用・データ保持期間経過後）
  Future<bool> permanentlyDeleteUserData(String uid) async {
    try {
      final batch = _firestore.batch();

      // ユーザーの基本情報を物理削除
      batch.delete(_firestore.collection('users').doc(uid));

      // フォロワーコレクションを物理削除
      final followersSnapshot = await _firestore
          .collection('users')
          .doc(uid)
          .collection('followers')
          .get();

      for (var doc in followersSnapshot.docs) {
        batch.delete(doc.reference);
      }

      // フォローコレクションを物理削除
      final followingSnapshot = await _firestore
          .collection('users')
          .doc(uid)
          .collection('following')
          .get();

      for (var doc in followingSnapshot.docs) {
        batch.delete(doc.reference);
      }

      // 投稿を物理削除
      final postsSnapshot = await _firestore
          .collection('posts')
          .where('firebase_uid', isEqualTo: uid)
          .get();

      for (var doc in postsSnapshot.docs) {
        // コメントも含めて削除
        final commentsSnapshot = await doc.reference
            .collection('comments')
            .get();
        for (var commentDoc in commentsSnapshot.docs) {
          batch.delete(commentDoc.reference);
        }
        batch.delete(doc.reference);
      }

      // 他の投稿へのコメントを物理削除
      final commentsSnapshot = await _firestore
          .collectionGroup('comments')
          .where('firebaseUid', isEqualTo: uid)
          .orderBy('timestamp')
          .get();

      for (var doc in commentsSnapshot.docs) {
        batch.delete(doc.reference);
      }

      await batch.commit();
      debugPrint('ユーザーデータを完全削除しました');
      return true;
    } catch (e) {
      debugPrint('完全削除エラー: $e');
      return false;
    }
  }

  // 削除されたユーザーの統計情報取得（管理者用）
  Future<Map<String, int>> getDeletedUserStatistics() async {
    try {
      // 削除されたユーザー数
      final deletedUsersSnapshot = await _firestore
          .collection('users')
          .where('deleted', isEqualTo: true)
          .get();

      // 削除された投稿数
      final deletedPostsSnapshot = await _firestore
          .collection('posts')
          .where('deleted', isEqualTo: true)
          .get();

      // 削除されたコメント数
      final deletedCommentsSnapshot = await _firestore
          .collectionGroup('comments')
          .where('deleted', isEqualTo: true)
          .orderBy('timestamp')
          .get();

      return {
        'deletedUsers': deletedUsersSnapshot.docs.length,
        'deletedPosts': deletedPostsSnapshot.docs.length,
        'deletedComments': deletedCommentsSnapshot.docs.length,
      };
    } catch (e) {
      debugPrint('統計情報取得エラー: $e');
      return {};
    }
  }

  // 再認証が必要な場合のメソッド
  Future<bool> reauthenticateUser(String password) async {
    try {
      final user = _auth.currentUser;
      if (user == null || user.email == null) return false;

      final credential = firebase_auth.EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );

      await user.reauthenticateWithCredential(credential);
      return true;
    } catch (e) {
      debugPrint('再認証エラー: $e');
      return false;
    }
  }

  // Google認証ユーザーの再認証
  Future<bool> reauthenticateWithGoogle() async {
    try {
      if (kIsWeb) {
        // Web環境での処理が必要な場合
        return false;
      }

      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return false;

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final credential = firebase_auth.GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final user = _auth.currentUser;
      if (user == null) return false;

      await user.reauthenticateWithCredential(credential);
      return true;
    } catch (e) {
      debugPrint('Google再認証エラー: $e');
      return false;
    }
  }

  // ユーザーをブロックする（サブコレクション版）
  Future<void> blockUser(String currentUid, String targetUid) async {
    final batch = FirebaseFirestore.instance.batch();

    // 現在のユーザーのblockedUsersサブコレクションに追加
    final blockRef = FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .collection('blockedUsers')
        .doc(targetUid);

    batch.set(blockRef, {
      'blocked_uid': targetUid,
      'blocked_at': FieldValue.serverTimestamp(),
      'checked': false,
    });

    // ターゲットユーザーのblockingUsersサブコレクションに追加（誰にブロックされているか）
    final blockingRef = FirebaseFirestore.instance
        .collection('users')
        .doc(targetUid)
        .collection('blockingUsers')
        .doc(currentUid);

    batch.set(blockingRef, {
      'blocker_uid': currentUid,
      'blocked_at': FieldValue.serverTimestamp(),
      'checked': false,
    });

    // 相互フォローを解除
    final currentUserFollowingRef = FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .collection('following')
        .doc(targetUid);

    final targetUserFollowingRef = FirebaseFirestore.instance
        .collection('users')
        .doc(targetUid)
        .collection('following')
        .doc(currentUid);

    final currentUserFollowersRef = FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .collection('followers')
        .doc(targetUid);

    final targetUserFollowersRef = FirebaseFirestore.instance
        .collection('users')
        .doc(targetUid)
        .collection('followers')
        .doc(currentUid);

    batch.delete(currentUserFollowingRef);
    batch.delete(targetUserFollowingRef);
    batch.delete(currentUserFollowersRef);
    batch.delete(targetUserFollowersRef);

    await batch.commit();
  }

  // ユーザーのブロックを解除する（サブコレクション版）
  Future<void> unblockUser(String currentUid, String targetUid) async {
    final batch = FirebaseFirestore.instance.batch();

    // 現在のユーザーのblockedUsersサブコレクションから削除
    final blockRef = FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .collection('blockedUsers')
        .doc(targetUid);

    // ターゲットユーザーのblockingUsersサブコレクションから削除
    final blockingRef = FirebaseFirestore.instance
        .collection('users')
        .doc(targetUid)
        .collection('blockingUsers')
        .doc(currentUid);

    batch.delete(blockRef);
    batch.delete(blockingRef);

    await batch.commit();
  }

  // 特定のユーザーをブロックしているかチェック（サブコレクション版）
  Future<bool> isBlocking(String currentUid, String targetUid) async {
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .collection('blockedUsers')
        .doc(targetUid)
        .get();

    return doc.exists;
  }

  // 特定のユーザーからブロックされているかチェック
  Future<bool> isBlockedBy(String currentUid, String targetUid) async {
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .collection('blockingUsers')
        .doc(targetUid)
        .get();

    return doc.exists;
  }

  // 相互ブロック状態をチェック（どちらかがブロックしているか）
  Future<bool> hasBlockRelation(String currentUid, String targetUid) async {
    final results = await Future.wait([
      isBlocking(currentUid, targetUid),
      isBlockedBy(currentUid, targetUid),
    ]);

    return results[0] || results[1]; // どちらかがtrueなら相互アクセス不可
  }

  // ブロックしているユーザーのリストを取得（サブコレクション版）
  Future<List<String>> getBlockedUsersList(String currentUid) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .collection('blockedUsers')
        .orderBy('blocked_at', descending: true)
        .get();

    return snapshot.docs.map((doc) => doc.id).toList();
  }

  // 自分をブロックしているユーザーのリストを取得（サブコレクション版）
  Future<List<String>> getBlockingUsersList(String currentUid) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .collection('blockingUsers')
        .orderBy('blocked_at', descending: true)
        .get();

    return snapshot.docs.map((doc) => doc.id).toList();
  }

  // ブロック関係を考慮したフォロワーリスト取得（更新版）
  Future<List<String>> getFollowersListExcludingBlocked(String userUid) async {
    try {
      final results = await Future.wait([
        // フォロワーリストを取得
        FirebaseFirestore.instance
            .collection('users')
            .doc(userUid)
            .collection('followers')
            .get(),
        // ブロックしているユーザーリストを取得
        getBlockedUsersList(userUid),
        // 自分をブロックしているユーザーリストを取得
        getBlockingUsersList(userUid),
      ]);

      final followersSnapshot = results[0] as QuerySnapshot;
      final blockedUsers = results[1] as List<String>;
      final blockingUsers = results[2] as List<String>;

      // ブロック関係にあるユーザーを除外
      final excludedUsers = {...blockedUsers, ...blockingUsers};

      return followersSnapshot.docs
          .map((doc) => doc.id)
          .where((uid) => !excludedUsers.contains(uid))
          .toList();
    } catch (e) {
      print('ブロック考慮フォロワーリスト取得エラー: $e');
      return [];
    }
  }

  // ブロック関係を考慮したフォローリスト取得（更新版）
  Future<List<String>> getFollowingListExcludingBlocked(String userUid) async {
    try {
      final results = await Future.wait([
        // フォローリストを取得
        FirebaseFirestore.instance
            .collection('users')
            .doc(userUid)
            .collection('following')
            .get(),
        // ブロックしているユーザーリストを取得
        getBlockedUsersList(userUid),
        // 自分をブロックしているユーザーリストを取得
        getBlockingUsersList(userUid),
      ]);

      final followingSnapshot = results[0] as QuerySnapshot;
      final blockedUsers = results[1] as List<String>;
      final blockingUsers = results[2] as List<String>;

      // ブロック関係にあるユーザーを除外
      final excludedUsers = {...blockedUsers, ...blockingUsers};

      return followingSnapshot.docs
          .map((doc) => doc.id)
          .where((uid) => !excludedUsers.contains(uid))
          .toList();
    } catch (e) {
      print('ブロック考慮フォローリスト取得エラー: $e');
      return [];
    }
  }

  // ブロック数を取得
  Future<int> getBlockedUsersCount(String uid) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('blockedUsers')
        .get();
    return snapshot.docs.length;
  }

  // 自分をブロックしているユーザー数を取得
  Future<int> getBlockingUsersCount(String uid) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('blockingUsers')
        .get();
    return snapshot.docs.length;
  }

  // 既存のgetFollowingUidsメソッドを更新（ブロック関係を考慮）
  Future<List<String>> getFollowingUidsExcludingBlocked(
    String firebaseUid,
  ) async {
    final followingUids = await getFollowingListExcludingBlocked(firebaseUid);

    // 自分自身のUIDを追加（自分は自分をブロックしていない前提）
    followingUids.add(firebaseUid);

    return followingUids;
  }

  // 既存の_logicalDeleteUserDataFromFirestoreメソッドに以下を追加：
  // await _logicalDeleteBlockRelations(uid); を適切な場所に挿入

  // ==================== 単語ブロック機能 ====================

  /// 単語をブロックする
  Future<void> blockWord(String currentUid, String word) async {
    try {
      if (word.trim().isEmpty) {
        throw Exception('ブロックする単語が空です');
      }

      final normalizedWord = word.trim().toLowerCase();

      // 重複チェック
      final existingDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUid)
          .collection('blockedWords')
          .doc(normalizedWord)
          .get();

      if (existingDoc.exists) {
        throw Exception('この単語は既にブロックされています');
      }

      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUid)
          .collection('blockedWords')
          .doc(normalizedWord)
          .set({
            'word': word.trim(), // 元の表記も保存
            'normalized_word': normalizedWord, // 正規化された単語
            'blocked_at': FieldValue.serverTimestamp(),
            'checked': false, // deletedの代わりにcheckedフラグを追加
          });

      debugPrint('単語「$word」をブロックしました');
    } catch (e) {
      debugPrint('単語ブロックエラー: $e');
      rethrow;
    }
  }

  /// 単語のブロックを解除する
  Future<void> unblockWord(String currentUid, String word) async {
    try {
      final normalizedWord = word.trim().toLowerCase();

      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUid)
          .collection('blockedWords')
          .doc(normalizedWord)
          .delete();

      debugPrint('単語「$word」のブロックを解除しました');
    } catch (e) {
      debugPrint('単語ブロック解除エラー: $e');
      rethrow;
    }
  }

  /// ブロックしている単語のリストを取得
  Future<List<Map<String, dynamic>>> getBlockedWordsList(
    String currentUid,
  ) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUid)
          .collection('blockedWords')
          .orderBy('blocked_at', descending: true)
          .get();

      return snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'id': doc.id,
          'word': data['word'] ?? doc.id,
          'normalized_word': data['normalized_word'] ?? doc.id,
          'blocked_at': data['blocked_at'],
        };
      }).toList();
    } catch (e) {
      debugPrint('ブロック単語リスト取得エラー: $e');
      return [];
    }
  }

  /// ブロックしている単語数を取得
  Future<int> getBlockedWordsCount(String uid) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('blockedWords')
          .get();
      return snapshot.docs.length;
    } catch (e) {
      debugPrint('ブロック単語数取得エラー: $e');
      return 0;
    }
  }

  /// 特定の単語がブロックされているかチェック
  Future<bool> isWordBlocked(String currentUid, String word) async {
    try {
      final normalizedWord = word.trim().toLowerCase();
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUid)
          .collection('blockedWords')
          .doc(normalizedWord)
          .get();

      return doc.exists;
    } catch (e) {
      debugPrint('単語ブロックチェックエラー: $e');
      return false;
    }
  }

  /// 投稿がブロック単語を含むかチェック（複数単語対応）
  Future<bool> containsBlockedWords(String currentUid, String text) async {
    try {
      if (text.trim().isEmpty) return false;

      // ブロックしている単語のリストを取得
      final blockedWords = await getBlockedWordsList(currentUid);
      if (blockedWords.isEmpty) return false;

      final normalizedText = text.toLowerCase();

      // 各ブロック単語をチェック
      for (final blockedWordData in blockedWords) {
        final normalizedWord = blockedWordData['normalized_word'] as String;
        if (normalizedText.contains(normalizedWord)) {
          debugPrint('ブロック単語「$normalizedWord」が投稿に含まれています');
          return true;
        }
      }

      return false;
    } catch (e) {
      debugPrint('ブロック単語チェックエラー: $e');
      return false; // エラー時は表示する方向で
    }
  }

  /// 投稿リストからブロック単語を含む投稿を除外
  Future<List<Post>> filterPostsByBlockedWords(
    String currentUid,
    List<Post> posts,
  ) async {
    try {
      if (posts.isEmpty) return posts;

      // ブロックしている単語のリストを取得
      final blockedWords = await getBlockedWordsList(currentUid);
      if (blockedWords.isEmpty) return posts;

      final normalizedBlockedWords = blockedWords
          .map((data) => data['normalized_word'] as String)
          .toSet();

      // 投稿をフィルタリング
      final filteredPosts = <Post>[];
      for (final post in posts) {
        bool containsBlockedWord = false;

        // 投稿内容をチェック
        final combinedText = '${post.content} ${post.explanation}'
            .toLowerCase();

        for (final blockedWord in normalizedBlockedWords) {
          if (combinedText.contains(blockedWord)) {
            containsBlockedWord = true;
            debugPrint(
              '投稿ID: ${post.firebasePid}, ブロック単語「$blockedWord」を含むため除外',
            );
            break;
          }
        }

        if (!containsBlockedWord) {
          filteredPosts.add(post);
        }
      }

      final excludedCount = posts.length - filteredPosts.length;
      if (excludedCount > 0) {
        debugPrint('ブロック単語により$excludedCount件の投稿を除外しました');
      }

      return filteredPosts;
    } catch (e) {
      debugPrint('投稿フィルタリングエラー: $e');
      return posts; // エラー時は元のリストを返す
    }
  }

  /// 複数の投稿を一括でブロック単語チェック（パフォーマンス向上版）
  Future<List<Post>> batchFilterPostsByBlockedWords(
    String currentUid,
    List<Post> posts,
  ) async {
    try {
      if (posts.isEmpty) return posts;

      // ブロック単語を一度だけ取得
      final blockedWordsData = await getBlockedWordsList(currentUid);
      if (blockedWordsData.isEmpty) return posts;

      final normalizedBlockedWords = blockedWordsData
          .map((data) => data['normalized_word'] as String)
          .toSet();

      // 正規表現パターンを作成（より効率的）
      final pattern = normalizedBlockedWords
          .map((word) => RegExp.escape(word))
          .join('|');
      final regex = RegExp(pattern, caseSensitive: false);

      // 投稿をフィルタリング
      final filteredPosts = posts.where((post) {
        final combinedText = '${post.content} ${post.explanation}';
        final hasBlockedWord = regex.hasMatch(combinedText);

        if (hasBlockedWord) {
          debugPrint('投稿ID: ${post.firebasePid} をブロック単語により除外');
        }

        return !hasBlockedWord;
      }).toList();

      final excludedCount = posts.length - filteredPosts.length;
      if (excludedCount > 0) {
        debugPrint('ブロック単語により$excludedCount件の投稿を除外しました');
      }

      return filteredPosts;
    } catch (e) {
      debugPrint('一括投稿フィルタリングエラー: $e');
      return posts; // エラー時は元のリストを返す
    }
  }

  /// 論理削除時にブロック単語も削除
  Future<void> _logicalDeleteBlockedWords(String uid) async {
    try {
      final batch = _firestore.batch();
      final now = FieldValue.serverTimestamp();

      // ブロックしている単語を論理削除
      final blockedWordsSnapshot = await _firestore
          .collection('users')
          .doc(uid)
          .collection('blockedWords')
          .get();

      for (var doc in blockedWordsSnapshot.docs) {
        batch.update(doc.reference, {'deleted': true, 'deleted_at': now});
      }

      await batch.commit();
      debugPrint('ブロック単語を論理削除しました');
    } catch (e) {
      debugPrint('ブロック単語論理削除エラー: $e');
      rethrow;
    }
  }

  /// 削除されたブロック単語の統計情報取得（管理者用）
  Future<Map<String, int>> getDeletedBlockedWordsStatistics() async {
    try {
      // 削除されたブロック単語数を取得
      final deletedWordsSnapshot = await _firestore
          .collectionGroup('blockedWords')
          .where('deleted', isEqualTo: true)
          .orderBy('blocked_at')
          .get();

      return {'deletedBlockedWords': deletedWordsSnapshot.docs.length};
    } catch (e) {
      debugPrint('ブロック単語統計情報取得エラー: $e');
      return {};
    }
  }

  /// よく使われるブロック単語の統計取得（管理者用）
  Future<List<Map<String, dynamic>>> getPopularBlockedWords({
    int limit = 20,
  }) async {
    try {
      // 全ユーザーのブロック単語を取得
      final snapshot = await _firestore
          .collectionGroup('blockedWords')
          .where('deleted', isEqualTo: false)
          .orderBy('blocked_at')
          .get();

      // 単語の使用回数をカウント
      final Map<String, int> wordCounts = {};
      final Map<String, String> wordDisplayNames = {};

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final normalizedWord = data['normalized_word'] as String;
        final displayWord = data['word'] as String;

        wordCounts[normalizedWord] = (wordCounts[normalizedWord] ?? 0) + 1;
        wordDisplayNames[normalizedWord] = displayWord;
      }

      // 使用回数でソートして上位を取得
      final sortedWords = wordCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      return sortedWords
          .take(limit)
          .map(
            (entry) => {
              'word': wordDisplayNames[entry.key] ?? entry.key,
              'normalized_word': entry.key,
              'count': entry.value,
            },
          )
          .toList();
    } catch (e) {
      debugPrint('人気ブロック単語統計取得エラー: $e');
      return [];
    }
  }
}

class ApiService {
  // エミュレーターを使用している場合:
  //アンドロイドエミュレータ
  /*
  static const String baseUrl = 'http://10.0.2.2:3001/api';
*/
  // Web用の設定
  static const String baseUrl = "http://localhost:3001/api";

  // ユーザープロフィール取得
  static Future<User> fetchUserProfile(String firebaseUid) async {
    final response = await http
        .get(
          Uri.parse('$baseUrl/users/profile/$firebaseUid'),
          headers: {'Content-Type': 'application/json'},
        )
        .timeout(const Duration(seconds: 10));

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return User.fromJson(data);
    } else {
      throw Exception('プロフィール情報の取得に失敗しました: ${response.statusCode}');
    }
  }

  // ユーザープロフィール更新
  static Future<User> updateUserProfile({
    required int userId,
    required String username,
    required String email,
    String? bio,
    String? photoURL,
  }) async {
    final response = await http.put(
      Uri.parse('$baseUrl/users/$userId'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({
        'username': username,
        'email': email,
        if (bio != null) 'bio': bio,
        if (photoURL != null) 'photo_url': photoURL,
      }),
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return User.fromJson(data);
    } else {
      throw Exception('プロフィール更新に失敗しました: ${response.statusCode}');
    }
  }

  // 投稿編集
  static Future<Post> updatePost({
    required String postId,
    required String content,
    String? category,
  }) async {
    final docRef = FirebaseFirestore.instance.collection('posts').doc(postId);

    await docRef.update({
      'content': content,
      if (category != null) 'category': category,
    });

    final snapshot = await docRef.get();
    final data = snapshot.data() as Map<String, dynamic>;

    return Post(
      firebasePid: data['firebase_uid'],
      content: data['content'],
      explanation: data['explanation'],
      truthComment: data['truth_comment'],
      lieComment: data['lie_comment'],
      actualTruth: data['actual_truth'],
      timestamp: (data['timestamp'] as Timestamp?),
      username: data['username'],
      firebaseUid: data['firebase_uid'],
      category: data['category'],
      truthVotes: data['truth_votes'] ?? 0,
      lieVotes: data['lie_votes'] ?? 0,
      comments: data['comments'] ?? 0,
      likes: data['likes'] ?? 0,
      shares: data['shares'] ?? 0,
      userVote: null,
      userLiked: false,
      deleted: data['deleted'] ?? false,
      revealed: data['revealed'] ?? false,
      photoURL: data["photo_url"] ?? "",
      isPremium: data['is_premium'] ?? false,
      anonymousId: data['anonymous_id'] ?? '',
    );
  }

  // 投稿削除
  static Future<void> deletePost(String postId) async {
    await FirebaseFirestore.instance.collection('posts').doc(postId).delete();
  }

  // いいね/投票機能
  static Future<void> votePost({
    required String postId,
    required String userId,
    required String voteType, // 'truth' or 'lie'
  }) async {
    final docRef = FirebaseFirestore.instance.collection('posts').doc(postId);

    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) {
        throw Exception('投稿が見つかりません');
      }
      final data = snapshot.data() as Map<String, dynamic>;
      final currentTruthVotes = data['truth_votes'] ?? 0;
      final currentLieVotes = data['lie_votes'] ?? 0;
      int newTruthVotes = currentTruthVotes;
      int newLieVotes = currentLieVotes;

      if (voteType == 'truth') {
        newTruthVotes++;
      } else if (voteType == 'lie') {
        newLieVotes++;
      }
      final newTotalVotes = newTruthVotes + newLieVotes;

      transaction.update(docRef, {
        'truth_votes': newTruthVotes,
        'lie_votes': newLieVotes,
        'total_votes': newTotalVotes,
      });
    });
  }

  // 既存の投稿データにtotal_votesフィールドを追加する一括更新関数
  static Future<void> updateExistingPostsWithTotalVotes() async {
    try {
      final QuerySnapshot querySnapshot = await FirebaseFirestore.instance
          .collection('posts')
          .get();

      final WriteBatch batch = FirebaseFirestore.instance.batch();

      for (final doc in querySnapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final truthVotes = data['truth_votes'] ?? 0;
        final lieVotes = data['lie_votes'] ?? 0;
        final totalVotes = truthVotes + lieVotes;

        batch.update(doc.reference, {'total_votes': totalVotes});
      }

      await batch.commit();
      print('既存の投稿データの更新が完了しました');
    } catch (e) {
      print('既存データの更新エラー: $e');
    }
  }

  // コメント投稿
  static Future<void> postComment({
    required String postId,
    required String firebaseUid,
    required String content,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/posts/$postId/comments'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'firebase_uid': firebaseUid, 'content': content}),
    );

    if (response.statusCode != 201) {
      throw Exception('コメントの投稿に失敗しました: ${response.statusCode}');
    }
  }
}

// 更新されたLoginWrapper - シンプル化
class LoginWrapper extends StatefulWidget {
  final AuthService authService;
  const LoginWrapper({super.key, required this.authService});

  @override
  State<LoginWrapper> createState() => _LoginWrapperState();
}

class _LoginWrapperState extends State<LoginWrapper> {
  bool _isSigningIn = false;

  Future<void> _handleSignIn(Future<User?> Function() signInMethod) async {
    if (_isSigningIn) return;

    setState(() {
      _isSigningIn = true;
    });

    try {
      final user = await signInMethod();
      // サインイン成功後はStreamBuilderが自動的に認証状態を検知して
      // AuthenticatedUserHandlerに遷移する
      if (user == null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('サインインに失敗しました')));
      }
    } catch (e) {
      debugPrint('サインインエラー: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('サインインに失敗しました: $e')));
      }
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
    return Scaffold(
      backgroundColor: const Color(0xFF0F1419),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Doubtly',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 40),

            // サインイン中の表示
            if (_isSigningIn) ...[
              const CircularProgressIndicator(color: Colors.indigoAccent),
              const SizedBox(height: 16),
              const Text('サインイン中...', style: TextStyle(color: Colors.grey)),
            ] else ...[
              // Google サインイン
              GoogleSignInButton(
                onSignInComplete: () => _handleSignIn(() async {
                  await widget.authService.handleWebGoogleSignInComplete();
                  return await widget.authService.getCurrentUser();
                }),
              ),

              const SizedBox(height: 20),

              // Apple サインイン（プラットフォーム対応）
              if (_isApplePlatform) ...[
                ElevatedButton.icon(
                  onPressed: () => _handleSignIn(() async {
                    final credential = await widget.authService
                        .signInWithApple();
                    if (credential != null) {
                      return await widget.authService.getCurrentUser();
                    }
                    return null;
                  }),
                  icon: const Icon(Icons.apple),
                  label: const Text('Appleでサインイン'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(260, 50),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // メールアドレスサインイン
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          EmailSignInScreen(authService: widget.authService),
                    ),
                  );
                },
                icon: const Icon(Icons.email),
                label: const Text('メールアドレスでサインイン'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  minimumSize: const Size(260, 50),
                ),
              ),

              const SizedBox(height: 16),

              // 匿名サインイン
              ElevatedButton.icon(
                onPressed: () => _handleSignIn(
                  widget.authService.signInAnonymouslyAndGetUser,
                ),
                icon: const Icon(Icons.person),
                label: const Text('匿名でサインイン'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.grey,
                  minimumSize: const Size(260, 50),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool get _isApplePlatform {
    if (kIsWeb) {
      return false;
    }
    try {
      return Platform.isIOS || Platform.isMacOS;
    } catch (e) {
      return false;
    }
  }
}

class LoginScreen extends StatelessWidget {
  final bool loading;
  final String? error;
  final VoidCallback onGoogleSignIn;
  final VoidCallback onAppleSignIn;
  final VoidCallback onEmailSignIn;
  final VoidCallback onAnonymousSignIn;

  const LoginScreen({
    super.key,
    required this.loading,
    required this.error,
    required this.onGoogleSignIn,
    required this.onAppleSignIn,
    required this.onEmailSignIn,
    required this.onAnonymousSignIn,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'ログイン',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 32),
              ElevatedButton.icon(
                onPressed: loading ? null : onGoogleSignIn,
                icon: const Icon(Icons.login),
                label: const Text('Googleでサインイン'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  minimumSize: const Size(double.infinity, 50),
                ),
              ),
              const SizedBox(height: 16),
              // Appleサインイン（iOS/macOSのみ）
              if (Platform.isIOS || Platform.isMacOS) ...[
                ElevatedButton.icon(
                  onPressed: loading ? null : onAppleSignIn,
                  icon: const Icon(Icons.apple),
                  label: const Text('Appleでサインイン'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 50),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // メールサインイン
              ElevatedButton.icon(
                onPressed: loading ? null : onEmailSignIn,
                icon: const Icon(Icons.email),
                label: const Text('メールアドレスでサインイン'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  minimumSize: const Size(double.infinity, 50),
                ),
              ),
              const SizedBox(height: 16),

              ElevatedButton.icon(
                onPressed: loading ? null : onAnonymousSignIn,
                icon: const Icon(Icons.person),
                label: const Text('匿名でサインイン'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.grey,
                  minimumSize: const Size(double.infinity, 50),
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 16),
                Text(error!, style: const TextStyle(color: Colors.red)),
              ],
              if (loading) ...[
                const SizedBox(height: 16),
                const CircularProgressIndicator(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class BirthdayRegistrationScreen extends StatefulWidget {
  final VoidCallback onRegistrationComplete;
  final VoidCallback onAgeRestrictionViolation;
  final AuthService authService;

  const BirthdayRegistrationScreen({
    super.key,
    required this.authService,
    required this.onRegistrationComplete,
    required this.onAgeRestrictionViolation,
  });

  @override
  State<BirthdayRegistrationScreen> createState() =>
      _BirthdayRegistrationScreenState();
}

class _BirthdayRegistrationScreenState
    extends State<BirthdayRegistrationScreen> {
  DateTime? _selectedDate;
  bool _isLoading = false;
  String? _errorMessage;

  // 年齢制限（13歳）をチェック
  bool _isAgeValid(DateTime birthDate) {
    final today = DateTime.now();
    final age = today.year - birthDate.year;
    final hasHadBirthdayThisYear =
        today.month > birthDate.month ||
        (today.month == birthDate.month && today.day >= birthDate.day);

    final actualAge = hasHadBirthdayThisYear ? age : age - 1;
    return actualAge >= 13;
  }

  // 生年月日選択のダイアログを表示
  Future<void> _selectDate() async {
    try {
      final now = DateTime.now();

      // より安全な日付計算
      final hundredYearsAgo = DateTime(now.year - 100, 1, 1);
      final thirteenYearsAgo = DateTime(now.year - 13, 12, 31);

      final pickedDate = await showDatePicker(
        context: context,
        initialDate: DateTime(now.year - 20, now.month, now.day), // より安全な初期日付
        firstDate: hundredYearsAgo,
        lastDate: now,
        // ロケール設定を一時的に削除してテスト
        // locale: const Locale('ja', 'JP'),
        helpText: '生年月日を選択',
        cancelText: 'キャンセル',
        confirmText: '決定',
        errorFormatText: '正しい日付を入力してください',
        errorInvalidText: '有効な日付を入力してください',
        fieldLabelText: '生年月日',
        fieldHintText: 'yyyy/mm/dd',
      );

      if (pickedDate != null) {
        setState(() {
          _selectedDate = pickedDate;
          _errorMessage = null;
        });
      }
    } catch (e) {
      // エラーをキャッチして表示
      setState(() {
        _errorMessage = '日付選択でエラーが発生しました: $e';
      });
      print('Date picker error: $e'); // デバッグ用
    }
  }

  // 生年月日を登録
  Future<void> _registerBirthday() async {
    if (_selectedDate == null) {
      setState(() {
        _errorMessage = '生年月日を選択してください';
      });
      return;
    }

    // 年齢チェック
    if (!_isAgeValid(_selectedDate!)) {
      setState(() {
        _errorMessage = null;
      });

      // 13歳未満の場合の警告ダイアログを表示
      await _showAgeRestrictionDialog();
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await widget.authService.updateUserBirthday(_selectedDate!);

      widget.onRegistrationComplete();
    } catch (e) {
      setState(() {
        _errorMessage = '登録に失敗しました: $e';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // 年齢制限違反時の警告ダイアログ
  Future<void> _showAgeRestrictionDialog() async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1A202C),
          title: const Row(
            children: [
              Icon(Icons.warning, color: Colors.orange, size: 28),
              SizedBox(width: 8),
              Text(
                '年齢制限',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: const Text(
            'このアプリは13歳以上の方のみご利用いただけます。\n\n'
            '申し訳ございませんが、サービスをご利用いただくことができません。',
            style: TextStyle(color: Colors.white70, fontSize: 16, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                setState(() {
                  _selectedDate = null;
                });
              },
              child: const Text(
                '生年月日を変更',
                style: TextStyle(color: Colors.blue),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                widget.onAgeRestrictionViolation();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: const Text('アプリを終了'),
            ),
          ],
        );
      },
    );
  }

  // 日付を日本語形式でフォーマット
  String _formatDate(DateTime date) {
    return '${date.year}年${date.month}月${date.day}日';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F1419),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A202C),
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text(
          '生年月日の登録',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 40),

            // アイコンとタイトル
            const Icon(Icons.cake, size: 64, color: Colors.indigoAccent),
            const SizedBox(height: 24),

            const Text(
              'サービス利用のため\n生年月日を登録してください',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),

            const Text(
              '※このアプリは13歳以上の方のみご利用いただけます',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.orange,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 48),

            // 生年月日選択ボタン
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _selectedDate != null
                      ? Colors.indigoAccent
                      : Colors.grey.shade600,
                  width: 2,
                ),
                color: const Color(0xFF1A202C),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _isLoading ? null : _selectDate,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today,
                          color: _selectedDate != null
                              ? Colors.indigoAccent
                              : Colors.grey,
                          size: 24,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            _selectedDate != null
                                ? _formatDate(_selectedDate!)
                                : '生年月日を選択してください',
                            style: TextStyle(
                              color: _selectedDate != null
                                  ? Colors.white
                                  : Colors.grey,
                              fontSize: 16,
                              fontWeight: _selectedDate != null
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios,
                          color: Colors.grey,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            if (_errorMessage != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error, color: Colors.red, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Colors.red, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const Spacer(),

            // 登録ボタン
            ElevatedButton(
              onPressed: _isLoading ? null : _registerBirthday,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigoAccent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 2,
              ),
              child: _isLoading
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        ),
                        SizedBox(width: 12),
                        Text('登録中...', style: TextStyle(fontSize: 16)),
                      ],
                    )
                  : const Text(
                      '登録して続行',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),

            const SizedBox(height: 24),

            // プライバシーに関する説明
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A202C),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.security, color: Colors.blue, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'プライバシーについて',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    '生年月日は年齢確認のためのみに使用され、他のユーザーには公開されません。',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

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

// DoubtSNSHomePage の変更（initialUserパラメータを追加）
class DoubtSNSHomePage extends StatefulWidget {
  final User? initialUser;

  const DoubtSNSHomePage({super.key, this.initialUser});

  @override
  State<DoubtSNSHomePage> createState() => _DoubtSNSHomePageState();
}

// ==================== ブロック単語管理画面 ====================

class BlockedWordsScreen extends StatefulWidget {
  final User currentUser;
  final AuthService authService;
  final VoidCallback onWordsUpdated;

  const BlockedWordsScreen({
    Key? key,
    required this.currentUser,
    required this.authService,
    required this.onWordsUpdated,
  }) : super(key: key);

  @override
  State<BlockedWordsScreen> createState() => _BlockedWordsScreenState();
}

class _BlockedWordsScreenState extends State<BlockedWordsScreen> {
  List<Map<String, dynamic>> blockedWords = [];
  bool isLoading = true;
  final TextEditingController _wordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadBlockedWords();
  }

  @override
  void dispose() {
    _wordController.dispose();
    super.dispose();
  }

  Future<void> _loadBlockedWords() async {
    try {
      final words = await widget.authService.getBlockedWordsList(
        widget.currentUser.firebaseUid,
      );
      setState(() {
        blockedWords = words;
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        isLoading = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('ブロック単語の読み込みに失敗しました: $e')));
    }
  }

  Future<void> _addBlockedWord() async {
    final word = _wordController.text.trim();
    if (word.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ブロックする単語を入力してください')));
      return;
    }

    try {
      await widget.authService.blockWord(widget.currentUser.firebaseUid, word);
      _wordController.clear();
      await _loadBlockedWords();

      // 🔥 改善: 非同期でコールバックを実行し、エラーハンドリングを追加
      Future.microtask(() async {
        try {
          widget.onWordsUpdated();
        } catch (e) {
          print('ブロック単語更新通知エラー: $e');
        }
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('「$word」をブロックしました')));
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('ブロックに失敗しました: $e')));
    }
  }

  Future<void> _removeBlockedWord(
    String normalizedWord,
    String displayWord,
  ) async {
    try {
      await widget.authService.unblockWord(
        widget.currentUser.firebaseUid,
        normalizedWord,
      );
      await _loadBlockedWords();

      // 🔥 改善: 非同期でコールバックを実行し、エラーハンドリングを追加
      Future.microtask(() async {
        try {
          widget.onWordsUpdated();
        } catch (e) {
          print('ブロック単語更新通知エラー: $e');
        }
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('「$displayWord」のブロックを解除しました')));
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('ブロック解除に失敗しました: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ブロック単語管理'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 1,
      ),
      body: Column(
        children: [
          // 単語追加セクション
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _wordController,
                    decoration: const InputDecoration(
                      hintText: 'ブロックする単語を入力',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onSubmitted: (_) => _addBlockedWord(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _addBlockedWord,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('ブロック'),
                ),
              ],
            ),
          ),
          const Divider(),

          // ブロック単語リスト
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : blockedWords.isEmpty
                ? const Center(
                    child: Text(
                      'ブロックしている単語はありません',
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    itemCount: blockedWords.length,
                    itemBuilder: (context, index) {
                      final wordData = blockedWords[index];
                      final displayWord = wordData['word'] as String;
                      final normalizedWord =
                          wordData['normalized_word'] as String;
                      final blockedAt = wordData['blocked_at'];

                      return ListTile(
                        leading: const Icon(Icons.block, color: Colors.red),
                        title: Text(
                          displayWord,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          blockedAt != null
                              ? 'ブロック日時: ${_formatDateTime(blockedAt)}'
                              : '',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete, color: Colors.grey),
                          onPressed: () => _showUnblockConfirmDialog(
                            normalizedWord,
                            displayWord,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _showUnblockConfirmDialog(String normalizedWord, String displayWord) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ブロック解除'),
        content: Text('「$displayWord」のブロックを解除しますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _removeBlockedWord(normalizedWord, displayWord);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('解除'),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(dynamic timestamp) {
    if (timestamp == null) return '';

    DateTime dateTime;
    if (timestamp is Timestamp) {
      dateTime = timestamp.toDate();
    } else if (timestamp is String) {
      dateTime = DateTime.parse(timestamp);
    } else {
      return '';
    }

    return '${dateTime.year}/${dateTime.month}/${dateTime.day} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}

class _DoubtSNSHomePageState extends State<DoubtSNSHomePage>
    with TickerProviderStateMixin {
  // エミュレーターを使用している場合:
  //  static const String apiBaseUrl = 'http://10.0.2.2:3001/api';
  // エミュレーターを使用している場合:
  //static const String apiBaseUrl = 'http://localhost:3001/api';

  //チュートリアル用
  bool isFirstTime = false;
  bool showTutorial = false;
  List<Post> tutorialPosts = [];
  int tutorialStep = 0; // 0: 投票, 1: いいね, 2: 投稿, 3: 完了
  bool showInfoNotice = false;
  final AuthService _authService = AuthService();

  List<Post> posts = [];
  String newPost = '';
  String newExp = '';
  Map<String, List<Comment>> postComments = {};
  List<String> blockedWords = [];
  bool _isFilteringPosts = false;
  bool _isFilteringRankings = false;
  // ...
  bool isAdmin = false;
  bool _isRefreshing = false;
  String postType = 'truth';
  String selectedDuration = '1h'; // デフォルトは1時間
  int activeTab = 0;
  User? currentUser;
  bool loading = false;
  String? error;
  Map<String, bool> showComments = {};
  Map<String, String> commentTexts = {};
  Map<String, String> editingTexts = {}; // 追加：編集中のテキスト
  Map<String, bool> showEditForm = {}; // 追加：編集フォームの表示状態
  Map<String, bool> userRevealStates = {};
  Map<String, bool> revealStates = {}; //openかいなか
  Timer? _loadNewerCooldownTimer;
  bool _isCooldownActive = false;
  bool showProfile = false;
  String editingUsername = '';
  String editingEmail = '';
  String selectedCategory = 'all'; // 追加：選択されたカテゴリ
  String postCategory = 'daily'; // 追加：投稿時のカテゴリ
  List<Post> myPosts = [];
  List<String> blockedUsers = [];
  List<Map<String, dynamic>> rankings = []; // 追加：ランキングデータ
  int activeMainTab = 0; // 追加：メインタブの管理用
  late TextEditingController _tCommentController;
  late TextEditingController _lCommentController;
  Map<String, TextEditingController> commentControllers = {};
  String newTComment = 'うまく見抜けましたね';
  String newLComment = '騙されましたね';
  ScrollController _scrollController = ScrollController();
  StreamSubscription<DocumentSnapshot>? _blockedWordsSubscription;
  bool _isLoadingNewer = false;
  bool _isLoadingOlder = false;
  final List<Map<String, String>> categories = [
    {'value': 'all', 'label': '全て'},
    {'value': 'daily', 'label': '日常'},
    {'value': 'trivia', 'label': 'うんちく'},
    {'value': 'science', 'label': '科学'},
    {'value': 'entertainment', 'label': 'エンタメ'},
    {'value': 'other', 'label': 'その他'},
  ];

  final List<Map<String, String>> durations = [
    {'value': '1h', 'label': '1時間'},
    {'value': '24h', 'label': '24時間'},
    {'value': '1w', 'label': '1週間'},
  ];
  late TabController _tabController;

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _hasCalledFetch = false;
  Timestamp? newestTimestamp; // 現在表示中の最新投稿のタイムスタンプ
  Timestamp? oldestTimestamp; // 現在表示中の最古投稿のタイムスタンプ

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _stopBlockedWordsListener();
    _scrollController.dispose();
    _tCommentController.dispose();
    _lCommentController.dispose();
    commentControllers.forEach((key, controller) {
      controller.dispose();
    });
    commentControllers.clear();
    super.dispose();
  }

  void _stopBlockedWordsListener() {
    _blockedWordsSubscription?.cancel();
    _blockedWordsSubscription = null;
  }

  Future<void> _initializeApp() async {
    try {
      // 1. まずユーザー初期化
      if (widget.initialUser != null) {
        currentUser = widget.initialUser;
        await _checkAdminStatus();
        await _checkFirstTimeAndInitialize();
      } else {
        await initializeUser();
      }

      // 2. ユーザーが確定してから他の初期化を実行
      if (currentUser != null) {
        await _loadBlockedUsers();
        await _loadBlockedWords();
        _startBlockedWordsListener();

        // 3. UI関連の初期化はWidgetsBinding.instance.addPostFrameCallbackで実行
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          try {
            if (!_hasCalledFetch && posts.isEmpty && !loading) {
              _hasCalledFetch = true;
              await fetchInitialPosts(isInitial: true);
            }

            if (activeMainTab == 1) {
              await fetchRankings();
              await _loadCommentsForRankings();
            }
            // ★ 重要通知のチェックを追加（少し遅延させて表示）
            Future.delayed(const Duration(milliseconds: 500), () {
              _checkAndShowImportantNotifications();
            });
          } catch (e) {
            print('Post frame callback error: $e');
            // エラーを状態に保存せず、ログのみ出力
          }
        });
      }

      // 4. コントローラーとリスナーの初期化
      _tabController = TabController(length: 2, vsync: this);
      _scrollController.addListener(_onScroll);
      _tCommentController = TextEditingController(text: newTComment);
      _lCommentController = TextEditingController(text: newLComment);

      // 5. 非同期でランキングとrevealStatesを読み込み
      fetchRankings().catchError((e) {
        print('Ranking fetch error: $e');
      });

      loadRevealStates().catchError((e) {
        print('Reveal states load error: $e');
      });
    } catch (e) {
      print('Initialization error: $e');
      // 致命的なエラーの場合のみ、ユーザーに表示
      if (e.toString().contains('permission') ||
          e.toString().contains('auth')) {
        setState(() {
          error = '初期化に失敗しました。再ログインしてください。';
        });
      }
    }
  }

  // ブロック単語が更新された時に呼び出す関数
  Future<void> onBlockedWordsUpdated() async {
    if (currentUser == null) return;

    // 同時実行を防ぐ
    if (_isFilteringPosts || _isFilteringRankings) {
      print('フィルタリング処理中のため、スキップします');
      return;
    }

    try {
      // ブロック単語リストを最新に更新
      await _loadBlockedWords();

      // 並行してフィルタリングを実行
      await Future.wait([
        _filterExistingPostsWithStatus(),
        _filterExistingRankingsWithStatus(),
      ]);

      print('ブロック単語更新完了');
    } catch (e) {
      print('ブロック単語更新エラー: $e');
      // エラーが発生してもアプリの動作を継続
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('ブロック単語の更新中にエラーが発生しました')));
    }
  }

  Future<void> _filterExistingPostsWithStatus() async {
    if (currentUser == null || posts.isEmpty || _isFilteringPosts) {
      return;
    }

    _isFilteringPosts = true;

    try {
      // バックグラウンドでフィルタリング実行
      final filteredPosts = await _authService.batchFilterPostsByBlockedWords(
        currentUser!.firebaseUid,
        posts,
      );

      // フィルタリング前後で投稿数が変わった場合のみ更新
      if (filteredPosts.length != posts.length) {
        final removedCount = posts.length - filteredPosts.length;

        setState(() {
          posts = filteredPosts;
          if (filteredPosts.isNotEmpty) {
            newestTimestamp = filteredPosts.first.timestamp;
            oldestTimestamp = filteredPosts.last.timestamp;
          } else {
            newestTimestamp = null;
            oldestTimestamp = null;
          }
        });

        print('タイムライン: ${removedCount}件の投稿を非表示にしました');

        // ユーザーに通知（控えめに）
        if (removedCount > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('ブロック単語を含む${removedCount}件の投稿を非表示にしました'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      print('既存投稿フィルタリングエラー: $e');
    } finally {
      _isFilteringPosts = false;
    }
  }

  // 🔥 新規: ステータス管理付きのランキングフィルタリング
  Future<void> _filterExistingRankingsWithStatus() async {
    if (currentUser == null || rankings.isEmpty || _isFilteringRankings) {
      return;
    }

    _isFilteringRankings = true;

    try {
      // ランキングデータをPostオブジェクトに変換
      final rankingPosts = rankings
          .map(
            (ranking) => Post(
              firebasePid: ranking['firebase_pid'] ?? '',
              username: ranking['username'] ?? '',
              content: ranking['content'] ?? '',
              category: ranking['category'] ?? '',
              truthVotes: ranking['truth_votes'] ?? 0,
              lieVotes: ranking['lie_votes'] ?? 0,
              likes: ranking['likes'] ?? 0,
              shares: ranking['shares'] ?? 0,
              comments: ranking['comments'] ?? 0,
              revealed: ranking['revealed'] ?? false,
              actualTruth: ranking['actual_truth'] ?? false,
              userVote: ranking['user_vote'],
              userLiked: ranking['user_liked'] ?? false,
              explanation: ranking['explanation'] ?? '',
              truthComment: ranking['truth_comment'] ?? '',
              lieComment: ranking['lie_comment'] ?? '',
              timestamp: ranking['timestamp'] ?? 0,
              firebaseUid: ranking['firebase_uid'] ?? '',
              photoURL: ranking['photoURL'] ?? '',
              isPremium: ranking['is_premium'] ?? false,
              anonymousId: ranking['anonymous_id'] ?? '',
              deleted: ranking['deleted'] ?? false,
            ),
          )
          .toList();

      // ブロック単語でフィルタリング
      final filteredPosts = await _authService.batchFilterPostsByBlockedWords(
        currentUser!.firebaseUid,
        rankingPosts,
      );

      // フィルタリング前後で投稿数が変わった場合のみ更新
      if (filteredPosts.length != rankings.length) {
        final removedCount = rankings.length - filteredPosts.length;

        final filteredRankings = filteredPosts
            .map(
              (post) => {
                'firebase_pid': post.firebasePid,
                'username': post.username,
                'content': post.content,
                'category': post.category,
                'truth_votes': post.truthVotes,
                'lie_votes': post.lieVotes,
                'likes': post.likes,
                'shares': post.shares,
                'comments': post.comments,
                'revealed': post.revealed,
                'actual_truth': post.actualTruth,
                'user_vote': post.userVote,
                'user_liked': post.userLiked,
                'explanation': post.explanation,
                'truth_comment': post.truthComment,
                'lie_comment': post.lieComment,
                'timestamp': post.timestamp,
                'firebase_uid': post.firebaseUid,
                'photoURL': post.photoURL,
                'is_premium': post.isPremium,
                'anonymous_id': post.anonymousId,
                'deleted': post.deleted,
              },
            )
            .toList();

        setState(() {
          rankings = filteredRankings;
        });

        print('ランキング: ${removedCount}件の投稿を非表示にしました');

        // ユーザーに通知（控えめに）
        if (removedCount > 0 && activeMainTab == 1) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('ブロック単語を含む${removedCount}件の投稿をランキングから非表示にしました'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      print('既存ランキングフィルタリングエラー: $e');
    } finally {
      _isFilteringRankings = false;
    }
  }

  // リアルタイムでブロック単語の変更を監視する関数
  void _startBlockedWordsListener() {
    if (currentUser == null) return;

    _blockedWordsSubscription = _firestore
        .collection('users')
        .doc(currentUser!.firebaseUid)
        .snapshots()
        .listen(
          (snapshot) {
            if (snapshot.exists) {
              final data = snapshot.data();
              final newBlockedWords = List<String>.from(
                data?['blocked_words'] ?? [],
              );

              // ブロック単語に変更があった場合のみ処理
              if (!_listEquals(blockedWords, newBlockedWords)) {
                blockedWords = newBlockedWords;
                print('ブロック単語が更新されました: $blockedWords');

                // 非同期でフィルタリング実行
                Future.microtask(() => onBlockedWordsUpdated());
              }
            }
          },
          onError: (error) {
            print('ブロック単語監視エラー: $error');
          },
        );
  }

  // 🔥 新規: リストの比較用ヘルパー関数
  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // 既存投稿をブロック単語でフィルタリングする関数
  Future<void> filterExistingPostsByBlockedWords() async {
    return _filterExistingPostsWithStatus();
  }

  Future<void> filterExistingRankingsByBlockedWords() async {
    return _filterExistingRankingsWithStatus();
  }

  // 🔥 改善: 既存のブロック単語読み込み処理にキャッシュ機能を追加
  Future<void> _loadBlockedWords() async {
    if (currentUser != null) {
      try {
        final blockedWordsData = await _authService.getBlockedWordsList(
          currentUser!.firebaseUid,
        );

        final newBlockedWords = blockedWordsData
            .map((data) => data['normalized_word'] as String)
            .toList();

        // 変更があった場合のみ更新
        if (!_listEquals(blockedWords, newBlockedWords)) {
          setState(() {
            blockedWords = newBlockedWords;
          });
          print('ブロック単語を読み込みました: $blockedWords');
        }
      } catch (e) {
        print('ブロック単語読み込みエラー: $e');
      }
    }
  }

  /// 単語ブロック画面を表示するメソッド
  void _showBlockedWordsScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BlockedWordsScreen(
          currentUser: currentUser!,
          authService: _authService,
          onWordsUpdated: () {
            // 🔥 改善: より効率的なコールバック
            Future.microtask(() async {
              try {
                await onBlockedWordsUpdated();
              } catch (e) {
                print('ブロック単語更新コールバックエラー: $e');
              }
            });
          },
        ),
      ),
    );
  }

  Future<void> _checkAdminStatus() async {
    if (currentUser?.firebaseUid != null) {
      // 方法3: カスタムクレームから判定（コメントアウト）
      final adminStatus = await AdminService.isAdminFromCustomClaims();

      setState(() {
        //isAdmin = adminStatus;
        isAdmin = true;
      });
    }
  }

  // ブロックしたユーザーのリストを読み込み
  Future<void> _loadBlockedUsers() async {
    if (currentUser != null) {
      try {
        // インスタンスメソッドとして呼び出し
        final blocked = await _authService.getBlockedUsersList(
          currentUser!.firebaseUid,
        );
        setState(() {
          blockedUsers = blocked;
        });
      } catch (e) {
        print('ブロックリスト取得エラー: $e');
      }
    }
  }

  Future<void> _checkFirstTime() async {
    try {
      // Firebase上のユーザー情報からチュートリアル完了状態を取得
      final bool hasSeenTutorial = await _authService.getUserTutorialStatus(
        currentUser!.firebaseUid,
      );

      setState(() {
        isFirstTime = !hasSeenTutorial;
        showTutorial = !hasSeenTutorial;
      });

      if (!hasSeenTutorial) {
        // チュートリアル用のダミーデータを生成
        //   FirebasePostService.initializeTutorialData();
        _loadTutorialPosts();
      }
    } catch (e) {
      print('チュートリアル状態確認エラー: $e');
    }
  }

  // チュートリアル画面で使用
  void _loadTutorialPosts() async {
    try {
      final fetchedPosts = await FirebasePostService.fetchTutorialPosts(
        currentUserUid: currentUser?.firebaseUid,
      );

      setState(() {
        tutorialPosts = fetchedPosts; // 正しい変数に代入
      });

      print('チュートリアル投稿を読み込みました: ${tutorialPosts.length}件');
    } catch (e) {
      print('チュートリアル投稿の読み込みエラー: $e');
    }
  }

  // チュートリアル用の投票処理
  // チュートリアル用の投票処理（reveal機能付き）
  void handleTutorialVote(String postId, String voteType) {
    print('チュートリアル投票: $postId に $voteType');

    // チュートリアルステップを進める
    if (tutorialStep == 0) {
      setState(() {
        tutorialStep = 1;
      });
    }

    // 投票結果をローカルで更新
    setState(() {
      final postIndex = tutorialPosts.indexWhere(
        (p) => p.firebasePid == postId,
      );
      if (postIndex != -1) {
        final currentPost = tutorialPosts[postIndex];
        final updatedPost = currentPost.copyWith(
          truthVotes: voteType == 'truth'
              ? currentPost.truthVotes + 1
              : currentPost.truthVotes,
          lieVotes: voteType == 'lie'
              ? currentPost.lieVotes + 1
              : currentPost.lieVotes,
          userVote: voteType,
          revealed: true, // 投票後にreveal状態にする
        );
        tutorialPosts[postIndex] = updatedPost;

        // revealStatesも更新
        revealStates[postId] = true;
      }
    });
  }

  // チュートリアル用のいいね処理
  void handleTutorialLike(String postId) {
    print('チュートリアルいいね: $postId');

    if (tutorialStep == 1) {
      setState(() {
        tutorialStep = 2;
      });
    }

    // いいね数をローカルで更新
    setState(() {
      final postIndex = tutorialPosts.indexWhere(
        (p) => p.firebasePid == postId,
      );
      if (postIndex != -1) {
        final currentPost = tutorialPosts[postIndex];
        final updatedPost = currentPost.copyWith(
          likes: currentPost.likes + 1,
          userLiked: true,
        );
        tutorialPosts[postIndex] = updatedPost;
      }
    });
  }

  // チュートリアル用のシェア処理
  void handleTutorialShare(String postId) {
    print('チュートリアルシェア: $postId');
    // 何もしない（またはメッセージ表示）
  }

  // チュートリアル完了処理を修正
  Future<void> _completeTutorial() async {
    if (currentUser != null) {
      try {
        // Firebase上でチュートリアル完了状態を更新
        await _authService.updateTutorialStatus(currentUser!.firebaseUid, true);

        // 現在のユーザー情報も更新
        setState(() {
          currentUser = currentUser!.copyWith(hasSeenTutorial: true);
        });
      } catch (e) {
        print('チュートリアル完了処理エラー: $e');
      }
    }

    setState(() {
      showTutorial = false;
      isFirstTime = false;
      tutorialPosts = []; // ←これが抜けているかも
      posts = []; // チュートリアル投稿をクリア
      tutorialStep = 0; // チュートリアルステップをリセット
    });

    Future.delayed(Duration(milliseconds: 300), () {
      fetchInitialPosts(isInitial: true);
    });
  }

  // チュートリアル用のオーバーレイUI
  Widget _buildTutorialOverlay() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withOpacity(0.7),
        child: Center(
          child: Container(
            margin: const EdgeInsets.all(32),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF1A202C),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.indigoAccent.withOpacity(0.3),
                width: 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.indigoAccent, Colors.purpleAccent],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.school,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'ようこそ！',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'これはチュートリアル用のタイムラインです。\n基本的な使い方を学んでみましょう！',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 16),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _completeTutorial,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.grey),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: const Text(
                          'スキップ',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          setState(() {
                            showTutorial = false;
                          });
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.indigoAccent,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: const Text('始める'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // チュートリアル用のステップガイド
  Widget _buildTutorialSteps() {
    if (!isFirstTime || showTutorial) return const SizedBox.shrink();

    String title = '';
    String message = '';
    String buttonText = '次へ';

    switch (tutorialStep) {
      case 0:
        title = 'ステップ1: 投票';
        message = '投稿の「真実」か「嘘」ボタンを押して、予想してみましょう。';
        break;
      case 1:
        title = 'ステップ2: いいねしてみよう';
        message = '面白いと思った投稿に「いいね」を押してみましょう。';
        break;
      case 2:
        title = 'ステップ3: 投稿してみよう';
        message =
            '投稿を作成して全世界に届けよう！\n投稿は投票対象となるため、真偽のラベルが必要です。\n「嘘」投稿は、その虚構性と意図を解説に明記してください。\n事実に見せかけた虚偽投稿は削除される可能性があります。';
        buttonText = '投稿を作成（チュートリアルを終わります）';
        break;
      default:
        return const SizedBox.shrink();
    }

    return Positioned(
      bottom: 100,
      left: 16,
      right: 16,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Colors.indigoAccent, Colors.purpleAccent],
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () {
                if (tutorialStep == 2) {
                  _showPostBottomSheet(); // 投稿画面を表示
                }
                setState(() {
                  tutorialStep += 1;
                  if (tutorialStep >= 3) {
                    _completeTutorial();
                  }
                });
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.white),
              child: Text(
                buttonText,
                style: const TextStyle(color: Colors.black),
              ),
            ),
          ],
        ),
      ),
    );
  }

  TextEditingController _getOrCreateCommentController(String postId) {
    if (!commentControllers.containsKey(postId)) {
      commentControllers[postId] = TextEditingController();
    }
    return commentControllers[postId]!;
  }

  // スクロール監視メソッド（チュートリアル中は無効化）
  void _onScroll() {
    // チュートリアル中は新しい投稿や古い投稿の読み込みを行わない
    if (isFirstTime) return;

    if (_scrollController.position.pixels <= 0 &&
        !_isLoadingNewer &&
        !_isCooldownActive) {
      // クールダウン開始
      _isCooldownActive = true;
      _loadNewerPosts();

      _loadNewerCooldownTimer?.cancel();
      _loadNewerCooldownTimer = Timer(const Duration(seconds: 2), () {
        _isCooldownActive = false;
      });
    } else if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent &&
        !_isLoadingOlder) {
      _isCooldownActive = true;
      _loadOlderPosts();
      _loadNewerCooldownTimer = Timer(const Duration(seconds: 2), () {
        _isCooldownActive = false;
      });
    }
  }

  // 新しい投稿を読み込む（重複読み込み防止付き）
  Future<void> _loadNewerPosts() async {
    if (_isLoadingNewer || posts.isEmpty) return;

    setState(() => _isLoadingNewer = true);

    try {
      await fetchNewerPosts();

      // 読み込み後、スクロール位置を少し調整（バウンス効果回避）
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          50.0, // 少し下にスクロール
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    } finally {
      setState(() => _isLoadingNewer = false);
    }
  }

  // 古い投稿を読み込む（重複読み込み防止付き）
  Future<void> _loadOlderPosts() async {
    if (_isLoadingOlder || posts.isEmpty) return;

    setState(() => _isLoadingOlder = true);

    try {
      await fetchOlderPosts();
    } finally {
      setState(() => _isLoadingOlder = false);
    }
  }

  // 新規追加：ユーザープロフィールページへのナビゲーション関数
  void _navigateToUserProfile(String userFirebaseUid) {
    // 自分自身の場合は何もしない、または自分のプロフィールページに遷移
    if (userFirebaseUid == currentUser!.firebaseUid) {
      // 自分のプロフィールページに遷移する場合
      // Navigator.pushNamed(context, '/my_profile');
      return;
    }

    // 他のユーザーのプロフィールページに遷移
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OtherUserProfilePage(
          targetUid: userFirebaseUid,
          currentUid: currentUser!.firebaseUid,
          authService: _authService,
          onVote: handleVote,
          onLike: handleLike,
          onShare: handleShare,
          onBlockUser: _handleBlockUser,
          onAddComment: handleAddComment,
          onDeleteComment: handleDeleteComment, // 追加
          onLikeComment: handleCommentLike, // 追加
          postComments: postComments, // 追加
          onDeletePost: handleDeletePost,
          onEditPost: handleEditPost,
          getVotePercentage: getVotePercentage,
          showComments: showComments,
          commentTexts: commentTexts,
          showEditForm: showEditForm,
          editingTexts: editingTexts,
          revealStates: revealStates,
          onUserTap: _navigateToUserProfile,
          onToggleComments: handleToggleComments,
          onReportComment: _onReportComment,
          onCommentTextChanged: (postId, text) {
            setState(() {
              commentTexts[postId] = text;
            });
          },
          onToggleEditForm: (postId) {
            setState(() {
              showEditForm[postId] = !(showEditForm[postId] ?? false);
              if (showEditForm[postId] == true) {
                editingTexts[postId] = posts
                    .firstWhere((p) => p.firebasePid == postId)
                    .content;
              }
            });
          },
          onEditTextChanged: (postId, text) {
            setState(() {
              editingTexts[postId] = text;
            });
          },
          onReportPost: _onReportPost,
        ),
      ),
    );
  }

  // 修正版：リビール状態のみを更新
  Future<void> loadRevealStates() async {
    final newRevealStates = <String, bool>{};
    for (final post in posts) {
      final postId = post.firebasePid;
      final isRevealed = await isRevealedByUser(postId);
      newRevealStates[postId] = isRevealed;
    }
    setState(() {
      revealStates = newRevealStates;
    });
  }

  Future<void> loadUserLikes() async {
    if (currentUser == null) return;

    try {
      // ユーザーのいいね状態を取得
      final userLikes = await FirebaseLikeService.getUserLikesBatch(
        currentUser!.firebaseUid,
        posts,
      );

      setState(() {
        posts = posts.map((post) {
          return Post(
            firebasePid: post.firebasePid,
            content: post.content,
            explanation: post.explanation,
            truthComment: post.truthComment,
            lieComment: post.lieComment,
            actualTruth: post.actualTruth,
            timestamp: post.timestamp,
            username: post.username,
            firebaseUid: post.firebaseUid,
            category: post.category,
            truthVotes: post.truthVotes,
            lieVotes: post.lieVotes,
            comments: post.comments,
            likes: post.likes,
            shares: post.shares,
            userVote: post.userVote,
            userLiked: userLikes[post.firebasePid] ?? false, // ←いいね状態を更新
            revealed: post.revealed,
            photoURL: post.photoURL,
            anonymousId: post.anonymousId,
            deleted: post.deleted,
            isPremium: post.isPremium,
          );
        }).toList();
      });
    } catch (e) {
      print('ユーザーいいね状態読み込みエラー: $e');
    }
  }

  Future<void> handleUpdateProfile() async {
    if (editingUsername.trim().isEmpty || currentUser == null) return;

    setState(() => loading = true);
    try {
      // Firebaseプロフィールを更新

      // バックエンドも更新
      if (currentUser!.userId != null) {
        final updatedUser = await ApiService.updateUserProfile(
          userId: currentUser!.userId!,
          username: editingUsername,
          email: editingEmail.isEmpty ? currentUser!.email : editingEmail,
        );

        setState(() {
          currentUser = updatedUser;
          showProfile = false;
          editingUsername = '';
          editingEmail = '';
          error = null;
        });

        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('プロフィールが更新されました')));

        await refreshCurrentPosts(); // プロフィール更新後に投稿を再取得
        await fetchMyPosts();
      } else {
        // バックエンドのユーザーIDがない場合（Firebaseのみ）
        setState(() {
          currentUser = currentUser!.copyWith(username: editingUsername);
          showProfile = false;
          editingUsername = '';
          editingEmail = '';
          error = null;
        });

        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('プロフィールが更新されました')));
        await refreshCurrentPosts();
      }
    } catch (e) {
      setState(() {
        error = 'プロフィール更新エラー: $e';
      });
    } finally {
      setState(() => loading = false);
    }
  }

  // プロフィールモーダル（更新版）
  Widget buildProfileModal() {
    return Container(
      color: Colors.black54,
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF1A202C),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (currentUser != null)
                Container(
                  padding: const EdgeInsets.all(16),
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2D3748),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        currentUser!.username,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _getSubscriptionColor(),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _getSubscriptionStatusText(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              SizedBox(
                width: 280,
                child: ElevatedButton(
                  onPressed: handleSubscription,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _getSubscriptionButtonColor(),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(_getSubscriptionButtonIcon(), size: 20),
                      const SizedBox(width: 8),
                      Text(
                        _getSubscriptionButtonText(),
                        style: const TextStyle(
                          fontSize: 16,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 280,
                child: ElevatedButton(
                  onPressed: _showBlockedWordsScreen,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 49, 49, 49),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.description_outlined,
                        size: 20,
                        color: Colors.white,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'ブロック単語管理',
                        style: TextStyle(fontSize: 16, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 280,
                child: ElevatedButton(
                  onPressed: handleTermsPrivacy,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 49, 49, 49),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.description_outlined,
                        size: 20,
                        color: Colors.white,
                      ),
                      SizedBox(width: 8),
                      Text(
                        '利用規約・プライバシーポリシー',
                        style: TextStyle(fontSize: 16, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // メニューボタン群
              SizedBox(
                width: 280,
                child: Column(
                  children: [
                    // アカウント削除ボタン
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: showDeleteAccountDialog,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color.fromARGB(
                            255,
                            172,
                            25,
                            14,
                          ), // ダークオレンジ
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.delete_forever,
                              size: 20,
                              color: Colors.white,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'アカウント削除',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    // 区切り線
                    Container(
                      height: 1,
                      color: Colors.grey.withValues(alpha: 0.3),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: handleNotifications,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color.fromARGB(
                                255,
                                49,
                                49,
                                49,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'お知らせ',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: handleContact,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color.fromARGB(
                                255,
                                49,
                                49,
                                49,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'お問い合わせ',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: handleSignOut,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color.fromARGB(
                                255,
                                172,
                                25,
                                14,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'サインアウト',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () =>
                                setState(() => showProfile = false),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color.fromARGB(
                                255,
                                49,
                                49,
                                49,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              '戻る',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 追加：利用規約・プライバシーポリシーボタンのハンドラー

  // DoubtSNASS クラスの handleTermsPrivacy メソッドを修正
  void handleTermsPrivacy() {
    // プロフィールモーダルを閉じる
    setState(() => showProfile = false);

    // 利用規約・プライバシーポリシー画面を表示（閲覧専用モード）
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => TermsPrivacyScreen(
          isViewOnlyMode: true, // 閲覧専用モードを指定
          onAgree: () => Navigator.of(context).pop(),
          onDecline: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  // サブスクリプション関連のヘルパーメソッド
  Color _getSubscriptionColor() {
    if (currentUser?.isPremiumUser == true) {
      return Colors.amber;
    } else if (currentUser?.isInTrial == true) {
      return Colors.blue;
    }
    return Colors.grey;
  }

  String _getSubscriptionStatusText() {
    if (currentUser?.isPremiumUser == true) {
      return 'プレミアム会員';
    } else if (currentUser?.isInTrial == true) {
      final daysLeft = currentUser!.trialEndDate!
          .difference(DateTime.now())
          .inDays;
      return '無料体験中 (残り${daysLeft}日)';
    }
    return '無料会員';
  }

  Color _getSubscriptionButtonColor() {
    if (currentUser?.isPremiumUser == true) {
      return Colors.green;
    }
    return Colors.amber;
  }

  IconData _getSubscriptionButtonIcon() {
    if (currentUser?.isPremiumUser == true) {
      return Icons.settings;
    }
    return Icons.star;
  }

  String _getSubscriptionButtonText() {
    if (currentUser?.isPremiumUser == true) {
      return 'サブスクリプション管理';
    }
    return 'プレミアムに登録';
  }

  // サブスクリプション処理
  void handleSubscription() {
    if (currentUser?.isPremiumUser == true) {
      // 既存のプレミアム会員の場合は管理画面を表示
      showSubscriptionManagementDialog();
    } else {
      // 無料会員または体験中の場合は登録画面を表示
      showSubscriptionRegistrationDialog();
    }
  }

  // サブスクリプション登録ダイアログ
  void showSubscriptionRegistrationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A202C),
        title: const Text('プレミアムプランに登録', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF2D3748),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber, width: 2),
              ),
              child: Column(
                children: [
                  const Icon(Icons.star, color: Colors.amber, size: 40),
                  const SizedBox(height: 12),
                  const Text(
                    'プレミアムプラン',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '¥100/月',
                    style: TextStyle(
                      color: Colors.amber,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '✨ プレミアム機能',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('• 広告なし', style: TextStyle(color: Colors.grey)),
                      Text(
                        '• 正解・不正解時のコメントの編集',
                        style: TextStyle(color: Colors.grey),
                      ),
                      Text('• 優先サポート', style: TextStyle(color: Colors.grey)),
                      Text('• 特別なバッジの表示', style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (currentUser?.isInTrial == true)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue),
                ),
                child: Text(
                  '無料体験期間中です\n${currentUser!.trialEndDate!.difference(DateTime.now()).inDays}日後に自動的に終了します',
                  style: const TextStyle(color: Colors.blue),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              processPurchase();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber,
              foregroundColor: Colors.black,
            ),
            child: const Text('購入する'),
          ),
        ],
      ),
    );
  }

  void showSubscriptionManagementDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A202C),
        title: const Text('サブスクリプション管理', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // プレミアム会員の場合の表示
            if (currentUser?.isPremiumUser == true) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF2D3748),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: Colors.green,
                      size: 40,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'プレミアム会員',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // サブスクリプション情報がある場合
                    if (currentUser?.subscription != null) ...[
                      Text(
                        '¥${currentUser!.subscription!.price.toInt()}/${_getPeriodText()}',
                        style: const TextStyle(
                          color: Colors.green,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // プラン情報を表示
                      Text(
                        _getPlanDisplayName(currentUser!.subscription!.plan),
                        style: const TextStyle(
                          color: Colors.amber,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 12),
                      // ステータス情報
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _getStatusColor(
                            currentUser!.subscription!.status,
                          ).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _getStatusColor(
                              currentUser!.subscription!.status,
                            ),
                          ),
                        ),
                        child: Text(
                          _getStatusDisplayName(
                            currentUser!.subscription!.status,
                          ),
                          style: TextStyle(
                            color: _getStatusColor(
                              currentUser!.subscription!.status,
                            ),
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (currentUser!.subscription!.endDate != null) ...[
                        Text(
                          '次回更新日: ${_formatDate(currentUser!.subscription!.endDate!)}',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 13,
                          ),
                        ),
                        if (currentUser!.isSubscriptionExpiringSoon)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.orange.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              '⚠️ まもなく期限切れです',
                              style: TextStyle(
                                color: Colors.orange,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                      // キャンセル予定の場合
                      if (currentUser!.subscription!.canceledAt != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            children: [
                              const Text(
                                '🔄 解約予定',
                                style: TextStyle(
                                  color: Colors.red,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                'キャンセル日: ${_formatDate(currentUser!.subscription!.canceledAt!)}',
                                style: const TextStyle(
                                  color: Colors.red,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ] else ...[
                      // サブスクリプション情報がない場合のフォールバック
                      const Text(
                        '100/月',
                        style: TextStyle(color: Colors.green, fontSize: 16),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'アクティブなサブスクリプション',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ],
                ),
              ),
            ] else ...[
              // プレミアム会員でない場合の表示
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF2D3748),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue, size: 40),
                    SizedBox(height: 12),
                    Text(
                      'プレミアム会員ではありません',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('閉じる'),
          ),
          // プレミアム会員の場合は解約ボタンを表示
          if (currentUser?.isPremiumUser == true && isSubscriptionActive)
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                showCancelSubscriptionDialog();
              },
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('解約する'),
            ),
          // プレミアム会員でない場合はアップグレードボタンを表示
          if (currentUser?.isPremiumUser != true)
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                showSubscriptionRegistrationDialog();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amber,
                foregroundColor: Colors.black,
              ),
              child: const Text('プレミアムに登録'),
            ),
        ],
      ),
    );
  }

  // 追加のヘルパーメソッド（もし存在しない場合）
  String _getPeriodText() {
    // サブスクリプションのプランから期間を返す
    if (currentUser?.subscription?.plan != null) {
      switch (currentUser!.subscription!.plan) {
        case SubscriptionPlan.premium:
          return '月'; // デフォルトで月額とする
        default:
          return '月';
      }
    }
    return '月';
  }

  String _formatDate(DateTime date) {
    return '${date.year}年${date.month}月${date.day}日';
  }

  // プラン名の表示用メソッド
  String _getPlanDisplayName(SubscriptionPlan plan) {
    switch (plan) {
      case SubscriptionPlan.free:
        return '無料プラン';
      case SubscriptionPlan.premium:
        return 'プレミアムプラン';

      default:
        return '無料プラン';
    }
  }

  // ステータス名の表示用メソッド
  String _getStatusDisplayName(SubscriptionStatus status) {
    switch (status) {
      case SubscriptionStatus.active:
        return 'アクティブ';
      case SubscriptionStatus.canceled:
        return 'キャンセル済み';
      case SubscriptionStatus.expired:
        return '期限切れ';

      default:
        return '不明';
    }
  }

  // ステータスカラーの取得メソッド
  Color _getStatusColor(SubscriptionStatus status) {
    switch (status) {
      case SubscriptionStatus.active:
        return Colors.green;
      case SubscriptionStatus.canceled:
        return Colors.red;
      case SubscriptionStatus.expired:
        return Colors.orange;

      default:
        return Colors.grey;
    }
  }

  // デバッグ用：現在のユーザー状態を確認するメソッド
  void debugUserStatus() {
    print('=== ユーザー状態デバッグ ===');
    print('currentUser: ${currentUser != null ? "存在" : "null"}');
    if (currentUser != null) {
      print('isPremiumUser: ${currentUser!.isPremiumUser}');
      print('isInTrial: ${currentUser!.isInTrial}');
      print(
        'subscription: ${currentUser!.subscription != null ? "存在" : "null"}',
      );
      if (currentUser!.subscription != null) {
        print('subscription status: ${currentUser!.subscription!.status}');
        print('subscription plan: ${currentUser!.subscription!.plan}');
        print('subscription price: ${currentUser!.subscription!.price}');
        print(
          'subscription startDate: ${currentUser!.subscription!.startDate}',
        );
        print('subscription endDate: ${currentUser!.subscription!.endDate}');
        print(
          'subscription canceledAt: ${currentUser!.subscription!.canceledAt}',
        );
      }
    }
    print('========================');
  }

  // サブスクリプションのステータス確認メソッド
  bool get isSubscriptionActive {
    if (currentUser?.subscription == null) return false;

    final subscription = currentUser!.subscription!;

    // ステータスがアクティブで、かつ期限切れでない場合
    bool statusActive = subscription.status == SubscriptionStatus.active;
    bool notExpired =
        subscription.endDate == null ||
        subscription.endDate!.isAfter(DateTime.now());
    bool notCanceled = subscription.canceledAt == null;

    return statusActive && notExpired && notCanceled;
  }

  // 解約確認ダイアログ
  void showCancelSubscriptionDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A202C),
        title: const Text(
          'サブスクリプションの解約',
          style: TextStyle(color: Colors.white),
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning, color: Colors.orange, size: 40),
            SizedBox(height: 16),
            Text(
              '本当に解約しますか？',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              '解約後もプレミアム機能は期限まで利用できます。',
              style: TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              cancelSubscription();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('解約する'),
          ),
        ],
      ),
    );
  }

  // 購入処理（モック実装）
  // 修正された購入処理メソッド
  void processPurchase() async {
    // 購入処理中のローディング表示
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        backgroundColor: Color(0xFF1A202C),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('購入処理中...', style: TextStyle(color: Colors.white)),
          ],
        ),
      ),
    );

    try {
      // モック処理（実際はApp Store/Google Play Store連携）
      await Future.delayed(const Duration(seconds: 2));

      final subscriptionManager = SubscriptionManager();

      // 重要：upgradeToPremiumから更新されたユーザーを受け取る
      final updatedUser = await subscriptionManager.upgradeToPremium(
        currentUser!.firebaseUid,
        'mock_external_subscription_id_${DateTime.now().millisecondsSinceEpoch}',
      );

      // ローディング閉じる
      Navigator.pop(context);

      // 重要：ユーザー状態を即座に更新
      if (updatedUser != null) {
        setState(() {
          currentUser = updatedUser;
        });

        print('プレミアム登録後のユーザー状態:');
        debugUserStatus(); // デバッグ出力
      } else {
        // フォールバック：ユーザー情報を再取得
        await refreshUserData();
      }

      // 成功ダイアログ表示
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF1A202C),
          title: const Text('購入完了', style: TextStyle(color: Colors.white)),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle, color: Colors.green, size: 60),
              SizedBox(height: 16),
              Text(
                'プレミアムプランに登録しました！',
                style: TextStyle(color: Colors.white),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      // ローディング閉じる（エラー時）
      Navigator.pop(context);

      print('購入処理エラー詳細: $e'); // デバッグ用

      // エラー処理
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF1A202C),
          title: const Text('エラー', style: TextStyle(color: Colors.white)),
          content: Text(
            '購入に失敗しました。\n$e',
            style: const TextStyle(color: Colors.white),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  void cancelSubscription() async {
    try {
      final service = FirebaseSubscriptionService();
      await service.cancelSubscription(
        currentUser!.firebaseUid,
        currentUser!.subscription!.subscriptionId,
      );

      // 重要：ユーザー情報を再取得して状態を更新
      await refreshUserData();

      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF1A202C),
          title: const Text('解約完了', style: TextStyle(color: Colors.white)),
          content: const Text(
            'サブスクリプションを解約しました。\n期限まではプレミアム機能をご利用いただけます。',
            style: TextStyle(color: Colors.white),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      print('解約処理エラー: $e'); // デバッグ用
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF1A202C),
          title: const Text('エラー', style: TextStyle(color: Colors.white)),
          content: Text(
            '解約に失敗しました。\n$e',
            style: const TextStyle(color: Colors.white),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> refreshUserData() async {
    try {
      print('ユーザーデータ更新開始...'); // デバッグ用

      if (currentUser?.firebaseUid != null) {
        // FirebaseからユーザーデータをFresh取得
        final updatedUser = await _authService.getCurrentUserFromFirebase(
          currentUser!.firebaseUid,
        );

        if (updatedUser != null) {
          setState(() {
            currentUser = updatedUser;
          });

          print('ユーザーデータ更新完了');
          // デバッグ用：更新後の状態を確認
          debugUserStatus();
        } else {
          print('更新されたユーザーデータがnullです');
        }
      }
    } catch (e) {
      print('ユーザーデータの更新に失敗: $e');
    }
  }

  void handleNotifications() {
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ユーザー情報の取得に失敗しました'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            NotificationScreen(userId: currentUser!.firebaseUid),
      ),
    );
  }

  // お問い合わせフォームへの遷移
  void handleContact() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ContactFormScreen()),
    );
  }

  // サインアウト
  Future<void> handleSignOut() async {
    await _authService.signOut();
    setState(() {
      currentUser = null;
      showProfile = false;
      editingUsername = '';
      editingEmail = '';
    });
  }

  Future<void> initializeUser() async {
    if (currentUser != null) return; // 既にユーザーが設定されている場合はスキップ

    setState(() {
      loading = true;
    });

    try {
      final user = await _authService.getCurrentUser();
      if (user != null && mounted) {
        setState(() {
          currentUser = user;
          loading = false;
        });
        await _checkFirstTimeAndInitialize();
      } else {
        setState(() {
          error = 'ユーザー情報の取得に失敗しました';
          loading = false;
        });
      }
    } catch (e) {
      setState(() {
        error = 'エラーが発生しました: $e';
        loading = false;
      });
    }
  }

  Future<void> _checkFirstTimeAndInitialize() async {
    if (currentUser == null) return;

    try {
      await _checkFirstTime();
    } catch (e) {
      print('初回チェックエラー: $e');
    }
  }

  Future<List<String>> getBlockedUserIds() async {
    if (currentUser != null) {
      try {
        // 最新のブロックリストを取得
        final blocked = await _authService.getBlockedUsersList(
          currentUser!.firebaseUid,
        );
        setState(() {
          blockedUsers = blocked;
        });
        return blocked;
      } catch (e) {
        print('ブロックリスト取得エラー: $e');
        // エラーが発生した場合は既存のリストを使用
        return blockedUsers;
      }
    }
    return blockedUsers; // currentUserがnullの場合は既存のリストを返す
  }

  List<Post> _filterPosts(List<Post> posts) {
    return posts
        .where((post) => !blockedUsers.contains(post.firebaseUid))
        .toList();
  }

  // 1. 新しい投稿を上側に追加する機能（ブロックユーザー除外版 + ブロック単語フィルタリング）
  Future<void> fetchNewerPosts() async {
    if (currentUser == null) {
      setState(() {
        error = 'ユーザー情報がありません。アプリを再起動してください。';
      });
      return;
    }

    setState(() => loading = true);

    try {
      final followingUids = await _authService.getFollowingUids(
        currentUser!.firebaseUid,
      );

      // ブロックしたユーザーのリストを取得
      final blockedUserIds = await getBlockedUserIds();

      // --- フォロー中の新しい投稿を取得（ブロックユーザー除外） ---
      List<Post> newFollowPosts = [];
      if (followingUids.isNotEmpty) {
        // ブロックユーザーを除外したフォローリストを作成
        final filteredFollowingUids = followingUids
            .where((uid) => !blockedUserIds.contains(uid))
            .toList();

        if (filteredFollowingUids.isNotEmpty) {
          Query query = _firestore
              .collection('posts')
              .where('firebase_uid', whereIn: filteredFollowingUids)
              .orderBy('timestamp', descending: true);

          if (newestTimestamp != null) {
            query = query.where('timestamp', isGreaterThan: newestTimestamp);
          }

          final snapshot = await query.get();
          final rawPosts = snapshot.docs
              .map((doc) => Post.fromFirestore(doc))
              .toList();

          // 追加のフィルタリング（念のため）
          newFollowPosts = _filterPosts(rawPosts);
        }
      }

      // --- ランダム投稿を取得（ブロックユーザー除外） ---
      List<Post> newRandomPosts = [];
      final followPostCount = newFollowPosts.length;
      int randomPostsNeeded = max(1, (followPostCount * 0.25).round());

      if (randomPostsNeeded > 0) {
        // 除外するUIDリスト（自分 + フォロー中 + ブロックユーザー）
        final excludeUids = {
          currentUser!.firebaseUid,
          ...followingUids.take(8),
          ...blockedUserIds,
        }.toList();

        // whereNotInの制限（10個まで）を考慮
        if (excludeUids.length <= 10) {
          try {
            Query randomQuery = _firestore
                .collection('posts')
                .where('firebase_uid', whereNotIn: excludeUids)
                .orderBy('timestamp', descending: true);

            if (newestTimestamp != null) {
              randomQuery = randomQuery.where(
                'timestamp',
                isGreaterThan: newestTimestamp,
              );
            }

            final randomSnapshot = await randomQuery
                .limit(randomPostsNeeded * 3)
                .get();
            final candidatePosts = randomSnapshot.docs
                .map((doc) => Post.fromFirestore(doc))
                .toList();

            candidatePosts.shuffle();
            newRandomPosts = candidatePosts.take(randomPostsNeeded).toList();
          } catch (e) {
            print('新しいランダム投稿取得エラー: $e');
          }
        } else {
          // whereNotInが使えない場合のフォールバック
          try {
            Query randomQuery = _firestore
                .collection('posts')
                .orderBy('timestamp', descending: true);

            if (newestTimestamp != null) {
              randomQuery = randomQuery.where(
                'timestamp',
                isGreaterThan: newestTimestamp,
              );
            }

            final randomSnapshot = await randomQuery
                .limit(randomPostsNeeded * 5)
                .get();
            final allPosts = randomSnapshot.docs
                .map((doc) => Post.fromFirestore(doc))
                .where((post) => !excludeUids.contains(post.firebaseUid))
                .toList();

            allPosts.shuffle();
            newRandomPosts = allPosts.take(randomPostsNeeded).toList();
          } catch (e) {
            print('フォールバック新しいランダム投稿取得エラー: $e');
          }
        }
      }

      // 新しい投稿をミックス
      final combinedNewPosts = [newFollowPosts, newRandomPosts];
      final mixedNewPosts = _mergeRandomly(combinedNewPosts);

      // ブロック単語フィルタリングを適用
      List<Post> filteredPosts = mixedNewPosts;
      if (currentUser != null) {
        filteredPosts = await _authService.batchFilterPostsByBlockedWords(
          currentUser!.firebaseUid,
          mixedNewPosts,
        );
      }

      if (filteredPosts.isNotEmpty) {
        setState(() {
          posts = [...filteredPosts, ...posts];
          newestTimestamp = filteredPosts.first.timestamp;
          error = null;
        });

        await loadRevealStates();
        await loadUserVotes();
        print('フィルタリング後の新しい投稿数: ${filteredPosts.length}');
      }
    } catch (e) {
      print('新しい投稿取得エラー: $e');
      setState(() {
        error = '新しい投稿の取得に失敗しました: $e';
      });
    } finally {
      setState(() => loading = false);
    }
  }

  // 2. 古い投稿を下側に追加する機能（ブロックユーザー除外版 + ブロック単語フィルタリング）
  Future<void> fetchOlderPosts() async {
    if (isFirstTime) {
      return;
    }

    if (currentUser == null) {
      setState(() {
        error = 'ユーザー情報がありません。アプリを再起動してください。';
      });
      return;
    }

    setState(() => loading = true);

    try {
      final followingUids = await _authService.getFollowingUids(
        currentUser!.firebaseUid,
      );

      // ブロックしたユーザーのリストを取得
      final blockedUserIds = await getBlockedUserIds();

      // --- フォロー中の古い投稿を取得（ブロックユーザー除外） ---
      List<Post> olderFollowPosts = [];
      if (followingUids.isNotEmpty) {
        // ブロックユーザーを除外したフォローリストを作成
        final filteredFollowingUids = followingUids
            .where((uid) => !blockedUserIds.contains(uid))
            .toList();

        if (filteredFollowingUids.isNotEmpty) {
          Query query = _firestore
              .collection('posts')
              .where('firebase_uid', whereIn: filteredFollowingUids)
              .orderBy('timestamp', descending: true)
              .limit(12);

          if (oldestTimestamp != null) {
            query = query.startAfter([oldestTimestamp]);
          }

          final snapshot = await query.get();
          final rawPosts = snapshot.docs
              .map((doc) => Post.fromFirestore(doc))
              .toList();

          olderFollowPosts = _filterPosts(rawPosts);
        }
      }

      // --- ランダムな古い投稿を取得（ブロックユーザー除外） ---
      List<Post> olderRandomPosts = [];
      final followPostCount = olderFollowPosts.length;
      int randomPostsNeeded;
      if (followPostCount < 8) {
        randomPostsNeeded = 15 - followPostCount;
      } else {
        randomPostsNeeded = 3;
      }

      if (randomPostsNeeded > 0) {
        final excludeUids = {
          currentUser!.firebaseUid,
          ...followingUids.take(8),
          ...blockedUserIds,
        }.toList();

        if (excludeUids.length <= 10) {
          try {
            Query randomQuery = _firestore
                .collection('posts')
                .where('firebase_uid', whereNotIn: excludeUids)
                .orderBy('timestamp', descending: true)
                .limit(randomPostsNeeded * 3);

            if (oldestTimestamp != null) {
              randomQuery = randomQuery.startAfter([oldestTimestamp]);
            }

            final randomSnapshot = await randomQuery.get();
            final candidatePosts = randomSnapshot.docs
                .map((doc) => Post.fromFirestore(doc))
                .toList();

            candidatePosts.shuffle();
            olderRandomPosts = candidatePosts.take(randomPostsNeeded).toList();
          } catch (e) {
            print('古いランダム投稿取得エラー: $e');
            // フォールバック処理は既存と同様
          }
        } else {
          // フォールバック処理（excludeUidsが多すぎる場合）
          try {
            Query fallbackQuery = _firestore
                .collection('posts')
                .orderBy('timestamp', descending: true)
                .limit(randomPostsNeeded * 5);

            if (oldestTimestamp != null) {
              fallbackQuery = fallbackQuery.startAfter([oldestTimestamp]);
            }

            final fallbackSnapshot = await fallbackQuery.get();
            final allPosts = fallbackSnapshot.docs
                .map((doc) => Post.fromFirestore(doc))
                .where((post) => !excludeUids.contains(post.firebaseUid))
                .toList();

            allPosts.shuffle();
            olderRandomPosts = allPosts.take(randomPostsNeeded).toList();
          } catch (fallbackError) {
            print('フォールバック古い投稿取得エラー: $fallbackError');
          }
        }
      }

      // 古い投稿をミックス
      final combinedOlderPosts = [olderFollowPosts, olderRandomPosts];
      final mixedOlderPosts = _mergeRandomly(combinedOlderPosts);

      // ブロック単語フィルタリングを適用
      List<Post> filteredPosts = mixedOlderPosts;
      if (currentUser != null && mixedOlderPosts.isNotEmpty) {
        filteredPosts = await _authService.batchFilterPostsByBlockedWords(
          currentUser!.firebaseUid,
          mixedOlderPosts,
        );
      }

      if (filteredPosts.isNotEmpty) {
        setState(() {
          posts = [...posts, ...filteredPosts];
          oldestTimestamp = filteredPosts.last.timestamp;
          error = null;
        });

        await loadRevealStates();
        await loadUserVotes();
        print('古いフォロー投稿数: ${olderFollowPosts.length}');
        print('古いランダム投稿数: ${olderRandomPosts.length}');
        print('フィルタリング前古い投稿数: ${mixedOlderPosts.length}');
        print('フィルタリング後古い投稿数: ${filteredPosts.length}');
        print('除外したブロックユーザー数: ${blockedUserIds.length}');
      }
    } catch (e) {
      print('古い投稿取得エラー: $e');
      setState(() {
        error = '古い投稿の取得に失敗しました: $e';
      });
    } finally {
      setState(() => loading = false);
    }
  }

  // 3. 初回投稿取得機能（ブロックユーザー除外版）
  Future<void> fetchInitialPosts({bool isInitial = false}) async {
    if (isFirstTime) {
      return;
    }

    if (currentUser == null) {
      setState(() {
        error = 'ユーザー情報がありません。アプリを再起動してください。';
        loading = false;
      });
      return;
    }

    if (isInitial) {
      setState(() {
        posts = [];
        newestTimestamp = null;
        oldestTimestamp = null;
      });

      try {
        final followingUids = await _authService.getFollowingUids(
          currentUser!.firebaseUid,
        );

        // ブロックしたユーザーのリストを取得
        final blockedUserIds = await getBlockedUserIds();

        // --- フォロー中投稿（15件、ブロックユーザー除外） ---
        List<Post> followPosts = [];
        if (followingUids.isNotEmpty) {
          final filteredFollowingUids = followingUids
              .where((uid) => !blockedUserIds.contains(uid))
              .toList();

          if (filteredFollowingUids.isNotEmpty) {
            final query = _firestore
                .collection('posts')
                .where('firebase_uid', whereIn: filteredFollowingUids)
                .orderBy('timestamp', descending: true)
                .limit(15);

            final snapshot = await query.get();
            final rawPosts = snapshot.docs
                .map((doc) => Post.fromFirestore(doc))
                .toList();

            followPosts = _filterPosts(rawPosts);
          }
        }

        // --- ランダム投稿の取得数を動的に決定 ---
        final followPostCount = followPosts.length;
        final baseRandomPosts = 5;
        int randomPostsNeeded;
        if (followPostCount < 15) {
          final shortage = 15 - followPostCount;
          randomPostsNeeded = baseRandomPosts + shortage;
        } else {
          randomPostsNeeded = baseRandomPosts;
        }

        // ランダム投稿を取得（ブロックユーザー除外）
        List<Post> otherPosts = [];

        final excludeUids = {
          currentUser!.firebaseUid,
          ...followingUids.take(8),
          ...blockedUserIds,
        }.toList();

        if (excludeUids.length <= 10) {
          try {
            final batchSize = min(randomPostsNeeded * 2, 50);

            // 最新投稿から取得
            final recentQuery = _firestore
                .collection('posts')
                .where('firebase_uid', whereNotIn: excludeUids)
                .orderBy('timestamp', descending: true)
                .limit(batchSize ~/ 2);

            // 少し古い投稿から取得
            final olderQuery = _firestore
                .collection('posts')
                .where('firebase_uid', whereNotIn: excludeUids)
                .orderBy('timestamp', descending: true)
                .limit(batchSize ~/ 2)
                .startAfter([
                  DateTime.now()
                      .subtract(Duration(days: 7))
                      .millisecondsSinceEpoch,
                ]);

            final recentSnapshot = await recentQuery.get();
            final olderSnapshot = await olderQuery.get();

            final recentPosts = recentSnapshot.docs
                .map((doc) => Post.fromFirestore(doc))
                .toList();

            final olderPosts = olderSnapshot.docs
                .map((doc) => Post.fromFirestore(doc))
                .toList();

            otherPosts = [...recentPosts, ...olderPosts];
            otherPosts.shuffle();
          } catch (e) {
            print('ランダム投稿取得エラー: $e');
          }
        } else {
          // フォールバック: whereNotInが使えない場合
          try {
            final fallbackQuery = _firestore
                .collection('posts')
                .orderBy('timestamp', descending: true)
                .limit(randomPostsNeeded * 3);

            final fallbackSnapshot = await fallbackQuery.get();
            final allPosts = fallbackSnapshot.docs
                .map((doc) => Post.fromFirestore(doc))
                .where((post) => !excludeUids.contains(post.firebaseUid))
                .toList();

            otherPosts = allPosts.toList();
            otherPosts.shuffle();
          } catch (fallbackError) {
            print('フォールバック投稿取得エラー: $fallbackError');
          }
        }

        // 必要な数だけランダム投稿を取得
        final selectedOtherPosts = otherPosts.take(randomPostsNeeded).toList();

        // 投稿をミックス
        final combinedList = [followPosts, selectedOtherPosts];
        final mixedPosts = _mergeRandomly(combinedList);

        setState(() {
          posts = mixedPosts;
          if (mixedPosts.isNotEmpty) {
            newestTimestamp = mixedPosts.first.timestamp;
            oldestTimestamp = mixedPosts.last.timestamp;
          }
          error = null;
        });

        await loadUserVotes();
        await loadRevealStates();

        // デバッグ用ログ
        print('フォロー投稿数: $followPostCount');
        print('ランダム投稿数: ${selectedOtherPosts.length}');
        print('合計投稿数: ${mixedPosts.length}');
        print('除外UID数: ${excludeUids.length}');
        print('ブロックユーザー数: ${blockedUserIds.length}');
      } catch (e) {
        print('投稿取得エラー: $e');
        setState(() {
          error = '投稿の取得に失敗しました: $e';
        });
      } finally {
        setState(() => loading = false);
      }
    } else {
      await loadUserVotes();
      await loadRevealStates();
    }
  }

  // 4. refreshCurrentPosts にもブロック単語フィルタリングを追加
  Future<void> refreshCurrentPosts() async {
    try {
      // 投稿を取得
      List<Post> fetchedPosts =
          await FirebaseVoteService.fetchPostsWithUserVotes(
            category: selectedCategory,
            currentUserUid: currentUser?.firebaseUid,
          );

      // ブロック単語フィルタリングを適用
      if (currentUser != null) {
        fetchedPosts = await _authService.batchFilterPostsByBlockedWords(
          currentUser!.firebaseUid,
          fetchedPosts,
        );
      }

      // いいね状態を一括取得
      if (currentUser != null && fetchedPosts.isNotEmpty) {
        final userLikes = await FirebaseLikeService.getUserLikes(
          currentUser!.firebaseUid,
          fetchedPosts,
        );

        // Reveal状態を一括取得
        final postIds = fetchedPosts.map((post) => post.firebasePid).toList();
        final userReveals = await FirebaseRevealService.getUserRevealStates(
          postIds,
          currentUser!.firebaseUid,
        );

        // 投稿データにユーザーの状態を統合
        fetchedPosts = fetchedPosts.map((post) {
          return post.copyWith(
            userLiked: userLikes[post.firebasePid] ?? false,
            revealed: userReveals[post.firebasePid] ?? false, // Reveal状態を設定
          );
        }).toList();
      }

      setState(() {
        posts = fetchedPosts;
        error = null;
      });

      print('投稿一覧取得成功: ${posts.length}件');
    } catch (e) {
      print('投稿取得エラー: $e');
      setState(() {
        error = '投稿の取得に失敗しました: $e';
      });
    }
  }

  // 5. fetchRankings にもブロック単語フィルタリングを追加
  Future<void> fetchRankings() async {
    setState(() {
      loading = true;
    });

    try {
      // 1. ランキング投稿を取得（ユーザー状態も含む）
      List<Post> rankedPosts = await FirebaseVoteService.fetchRankedPosts(
        selectedCategory,
        duration: selectedDuration,
        currentUserUid: currentUser?.firebaseUid, // 🔥 ここが重要: ユーザーIDを渡す
      );

      // 2. ブロック単語フィルタリングを適用
      if (currentUser != null) {
        rankedPosts = await _authService.batchFilterPostsByBlockedWords(
          currentUser!.firebaseUid,
          rankedPosts,
        );
      }

      // 3. 投稿をマップ形式に変換（ユーザー状態を保持）
      final newRankings = rankedPosts
          .map(
            (post) => {
              'firebase_pid': post.firebasePid,
              'username': post.username,
              'content': post.content,
              'category': post.category,
              'truth_votes': post.truthVotes,
              'lie_votes': post.lieVotes,
              'likes': post.likes,
              'shares': post.shares,
              'comments': post.comments,
              'revealed': post.revealed,
              'actual_truth': post.actualTruth,
              'user_vote': post.userVote, // 🔥 修正: Postオブジェクトから取得
              'user_liked': post.userLiked, // 🔥 修正: Postオブジェクトから取得
              'explanation': post.explanation,
              'truth_comment': post.truthComment,
              'lie_comment': post.lieComment,
              'timestamp': post.timestamp,
              'firebase_uid': post.firebaseUid,
              'photoURL': post.photoURL,
              'is_premium': post.isPremium,
              'anonymous_id': post.anonymousId,
              'deleted': post.deleted,
            },
          )
          .toList();

      // 4. revealStates を更新（既にfetchRankedPostsで設定済みだが、ローカル状態も更新）
      final postIds = rankedPosts.map((post) => post.firebasePid).toList();
      for (int i = 0; i < postIds.length; i++) {
        final postId = postIds[i];
        final post = rankedPosts[i];
        revealStates[postId] = post.revealed;
      }

      // 5. state を更新
      setState(() {
        rankings = newRankings;
      });

      print('ランキング取得成功: ${rankings.length}件');
    } catch (e) {
      print('ランキング取得失敗: $e');
    } finally {
      setState(() {
        loading = false;
      });
    }
  }

  Future<void> loadRevealStatesForRankings(List<dynamic> rankings) async {
    final userId = currentUser?.firebaseUid;
    if (userId == null) return;

    final postIds = rankings
        .map((r) => r['firebase_pid'] as String?)
        .whereType<String>()
        .toList();

    if (postIds.isEmpty) return;
    final Map<String, bool> newStates = {};

    for (final postId in postIds) {
      final docSnapshot = await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('reveals')
          .doc(userId)
          .get();

      if (docSnapshot.exists) {
        final data = docSnapshot.data();
        final revealed = data?['revealed'] == true;
        newStates[postId] = revealed;
      }
    }

    setState(() {
      revealStates.addAll(newStates);
    });
  }

  List<Post> _mergeRandomly(List<List<Post>> lists) {
    List<Post> merged = [];

    // すべてのリストを結合
    for (List<Post> list in lists) {
      merged.addAll(list);
    }

    // シャッフル
    merged.shuffle();

    return merged;
  }

  Future<List<Post>> fetchRankedPosts(
    String category, {
    String duration = '1h',
  }) async {
    try {
      Query query = _firestore.collection('posts');

      // 時間範囲に応じた Timestamp を計算
      DateTime now = DateTime.now();
      DateTime startTime;

      if (duration == '1h') {
        startTime = now.subtract(const Duration(hours: 1));
      } else if (duration == '24h') {
        startTime = now.subtract(const Duration(hours: 24));
      } else if (duration == '1w') {
        startTime = now.subtract(const Duration(days: 7));
      } else {
        startTime = now.subtract(const Duration(days: 365)); // 万一のfallback
      }

      query = query.where(
        'timestamp',
        isGreaterThanOrEqualTo: Timestamp.fromDate(startTime),
      );

      if (category != 'all') {
        query = query.where('category', isEqualTo: category);
      }

      final querySnapshot = await query
          .orderBy('truth_votes', descending: true)
          .limit(10)
          .get();

      return querySnapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        data['id'] = doc.id;
        return Post.fromFirestore(doc);
      }).toList();
    } catch (e) {
      print('ランキング取得エラー: $e');
      throw Exception('ランキング取得に失敗しました: $e');
    }
  }

  Future<void> fetchMyPosts() async {
    if (currentUser == null) {
      setState(() {
        error = 'ユーザー情報がありません。アプリを再起動してください。';
        loading = false;
      });
      return;
    }

    setState(() => loading = true);
    try {
      final posts = await FirebasePostService.fetchUserPosts(
        firebaseUid: currentUser!.firebaseUid,
        category: selectedCategory,
      );
      setState(() {
        myPosts = posts;
        error = null;
      });
    } catch (e) {
      print('自分の投稿取得エラー: $e');
      setState(() {
        error = '自分の投稿の取得に失敗しました: $e';
      });
    } finally {
      setState(() => loading = false);
    }
  }

  Future<void> loadUserVotes() async {
    if (currentUser == null) return;

    try {
      final userVotes = await FirebaseVoteService.getUserVotes(
        currentUser!.firebaseUid,
      );

      setState(() {
        posts = posts.map((post) {
          return Post(
            firebasePid: post.firebasePid,
            content: post.content,
            explanation: post.explanation,
            truthComment: post.truthComment,
            lieComment: post.lieComment,
            actualTruth: post.actualTruth,
            timestamp: post.timestamp,
            username: post.username,
            firebaseUid: post.firebaseUid,
            category: post.category,
            truthVotes: post.truthVotes,
            lieVotes: post.lieVotes,
            comments: post.comments,
            likes: post.likes,
            shares: post.shares,
            userVote: userVotes[post.firebasePid], // ここで投票状態を更新
            deleted: post.deleted,
            userLiked: post.userLiked,
            revealed: post.revealed,
            photoURL: post.photoURL,
            anonymousId: post.anonymousId,
            isPremium: post.isPremium,
          );
        }).toList();
      });
    } catch (e) {
      print('ユーザー投票状態読み込みエラー: $e');
    }
  }

  // 2. 投票処理関数を修正（投票後に状態を更新）
  Future<void> handleVote(String postId, String voteType) async {
    if (currentUser == null) return;

    try {
      // 1. 先にローカル状態を更新（即座にUI反映）
      setState(() {
        revealStates[postId] = true;

        // 投稿リスト内の該当投稿も即座に更新
        final postIndex = posts.indexWhere(
          (post) => post.firebasePid == postId,
        );
        if (postIndex != -1) {
          posts[postIndex] = Post(
            firebasePid: posts[postIndex].firebasePid,
            content: posts[postIndex].content,
            explanation: posts[postIndex].explanation,
            truthComment: posts[postIndex].truthComment,
            lieComment: posts[postIndex].lieComment,
            actualTruth: posts[postIndex].actualTruth,
            timestamp: posts[postIndex].timestamp,
            username: posts[postIndex].username,
            firebaseUid: posts[postIndex].firebaseUid,
            category: posts[postIndex].category,
            truthVotes: posts[postIndex].truthVotes,
            lieVotes: posts[postIndex].lieVotes,
            comments: posts[postIndex].comments,
            likes: posts[postIndex].likes,
            shares: posts[postIndex].shares,
            userVote: voteType, // 投票状態を更新
            userLiked: posts[postIndex].userLiked,
            revealed: true, // reveal状態を更新
            photoURL: posts[postIndex].photoURL,
            deleted: posts[postIndex].deleted,
            isPremium: posts[postIndex].isPremium,
            anonymousId: posts[postIndex].anonymousId,
          );
        }
      });

      // 2. Firestoreに投票を保存
      final success = await FirebaseVoteService.handleVote(
        postId: postId,
        userId: currentUser!.firebaseUid,
        voteType: voteType,
      );

      if (success) {
        // 3. バックグラウンドで最新データを取得して同期
        await _updateSinglePostData(postId);
      } else {
        // 失敗した場合は状態を元に戻す
        setState(() {
          revealStates[postId] = false;
        });
      }
    } catch (e) {
      print('投票処理エラー: $e');
      setState(() {
        error = '投票に失敗しました: $e';
      });
    }
  }

  // 修正版：_updateSinglePostData関数
  Future<void> _updateSinglePostData(String postId) async {
    if (currentUser == null) return;

    try {
      // Firestoreから最新の投稿データを取得
      final postDoc = await _firestore.collection('posts').doc(postId).get();
      if (!postDoc.exists) return;

      // ユーザーの投票状態を取得
      final userVote = await FirebaseVoteService.getUserVoteForPost(
        currentUser!.firebaseUid,
        postId,
      );

      // ユーザーのreveal状態を取得（重要！）
      final isRevealed = await FirebaseRevealService.isRevealedByUser(
        postId,
        currentUser!.firebaseUid,
      );

      // 投稿データを更新
      final updatedPost = Post.fromFirestore(postDoc);
      final postWithUserVote = Post(
        firebasePid: updatedPost.firebasePid,
        content: updatedPost.content,
        explanation: updatedPost.explanation,
        truthComment: updatedPost.truthComment,
        lieComment: updatedPost.lieComment,
        actualTruth: updatedPost.actualTruth,
        timestamp: updatedPost.timestamp,
        username: updatedPost.username,
        firebaseUid: updatedPost.firebaseUid,
        category: updatedPost.category,
        truthVotes: updatedPost.truthVotes,
        lieVotes: updatedPost.lieVotes,
        comments: updatedPost.comments,
        likes: updatedPost.likes,
        shares: updatedPost.shares,
        userVote: userVote, // 最新の投票状態を設定
        userLiked: updatedPost.userLiked,
        revealed: isRevealed, // ←ここを修正！サブコレクションから取得した値を使用
        photoURL: updatedPost.photoURL,
        deleted: updatedPost.deleted,
        isPremium: updatedPost.isPremium,
        anonymousId: updatedPost.anonymousId,
      );

      // ローカルの投稿リストを更新
      setState(() {
        posts = posts.map((post) {
          return post.firebasePid == postId ? postWithUserVote : post;
        }).toList();
      });
    } catch (e) {
      print('投稿データ更新エラー: $e');
    }
  }

  Future<void> submitPost() async {
    if (newPost.trim().isEmpty || currentUser == null) {
      setState(() {
        error = '投稿内容が空です。';
      });
      return;
    }

    setState(() => loading = true);

    try {
      // FirebasePostService.createPostを使用（不適切単語チェック付き）
      await FirebasePostService.createPost(
        firebaseUid: currentUser!.firebaseUid,
        username: currentUser!.username,
        content: newPost.trim(),
        explanation: newExp.trim(),
        truthComment: newTComment.trim().isEmpty
            ? 'うまく見抜けましたね'
            : newTComment.trim(),
        lieComment: newLComment.trim().isEmpty ? '騙されましたね' : newLComment.trim(),
        category: postCategory,
        actualTruth: postType == 'truth',
        anonymousId: currentUser!.anonymousId,
        isPremium: currentUser!.isPremiumUser,
      );

      // 投稿後の状態更新
      setState(() {
        newPost = '';
        newExp = '';
        newTComment = '';
        newLComment = '';
        // コントローラーもクリア
        _tCommentController.clear();
        _lCommentController.clear();
        activeTab = 0;
        error = null;
        loading = false;
      });

      // 投稿一覧を更新（必要に応じて）
      await fetchNewerPosts();

      // 成功メッセージを表示
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('投稿しました'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } on InappropriateContentException catch (e) {
      // 不適切単語が検出された場合
      setState(() => loading = false);

      if (mounted) {
        _showInappropriateWordsDialog(e.foundWords);
      }
    } catch (e) {
      print('投稿エラー: $e');
      setState(() {
        error = '投稿に失敗しました: $e';
        loading = false;
      });

      // エラーメッセージを表示
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('投稿に失敗しました: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  // 不適切単語検出時のダイアログ
  void _showInappropriateWordsDialog(List<String> words) {
    showDialog(
      context: context,
      barrierDismissible: false, // ダイアログ外タップで閉じないように
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: Row(
          children: const [
            Icon(Icons.warning_amber_rounded, color: Colors.orange),
            SizedBox(width: 8),
            Text(
              '不適切な単語が検出されました',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '以下の単語が含まれているため投稿できません：',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A202C),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.withOpacity(0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: words
                      .map(
                        (word) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.close,
                                color: Colors.red,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                word,
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.withOpacity(0.3)),
                ),
                child: Row(
                  children: const [
                    Icon(Icons.info_outline, color: Colors.blue, size: 16),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '投稿内容を修正してから再度お試しください。',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              backgroundColor: Colors.indigoAccent.withOpacity(0.1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                '修正する',
                style: TextStyle(
                  color: Colors.indigoAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // いいね機能の実装例（メインのページまたはコントローラー内）
  Future<void> handleLike(String postId) async {
    if (currentUser == null) return;

    try {
      // Firestoreでいいね状態を更新
      await FirebaseLikeService.toggleLike(postId, currentUser!.firebaseUid);

      // ローカルの投稿データを更新
      setState(() {
        posts = posts.map((post) {
          if (post.firebasePid == postId) {
            final newUserLiked = !post.userLiked;
            final newLikes = newUserLiked ? post.likes + 1 : post.likes - 1;

            return Post(
              firebasePid: post.firebasePid,
              content: post.content,
              explanation: post.explanation,
              truthComment: post.truthComment,
              lieComment: post.lieComment,
              actualTruth: post.actualTruth,
              timestamp: post.timestamp,
              username: post.username,
              firebaseUid: post.firebaseUid,
              category: post.category,
              truthVotes: post.truthVotes,
              lieVotes: post.lieVotes,
              comments: post.comments,
              deleted: post.deleted,
              anonymousId: post.anonymousId,
              likes: newLikes, // ←いいね数を更新
              shares: post.shares,
              userVote: post.userVote,
              userLiked: newUserLiked, // ←ユーザーのいいね状態を更新
              revealed: post.revealed,
              photoURL: post.photoURL,
              isPremium: post.isPremium,
            );
          }
          return post;
        }).toList();
      });

      print('いいね状態を更新しました: $postId');
    } catch (e) {
      print('いいね更新エラー: $e');
      // エラーハンドリング
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('いいねの更新に失敗しました: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> handleShare(String postId) async {
    if (currentUser == null) return;

    try {
      // シェア記録を作成
      await _firestore.collection('shares').add({
        'post_id': postId,
        'firebase_uid': currentUser!.firebaseUid,
        'timestamp': FieldValue.serverTimestamp(),
      });

      // 投稿のシェア数を更新
      final postRef = _firestore.collection('posts').doc(postId);
      await postRef.update({'shares': FieldValue.increment(1)});

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('シェアしました！')));

      await refreshCurrentPosts();

      setState(() {
        error = null;
      });
    } catch (e) {
      print('シェアエラー: $e');
      setState(() {
        error = 'シェアに失敗しました: $e';
      });
    }
  }

  Future<void> loadComments(String postId) async {
    if (currentUser == null) return;

    try {
      // FirebaseCommentService.getCommentsWithLikeStatusを使用
      final comments = await FirebaseCommentService.getCommentsWithLikeStatus(
        postId,
        currentUser!.firebaseUid,
      );

      setState(() {
        postComments[postId] = comments;
      });
    } catch (e) {
      print('コメント読み込みエラー: $e');
    }
  }

  // コメント追加（deleted初期値追加）
  Future<void> handleAddComment(String postId, String content) async {
    if (currentUser == null || content.trim().isEmpty) return;

    try {
      // サブコレクションのcommentsに追加
      await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .add({
            'firebaseUid': currentUser!.firebaseUid,
            'username': currentUser!.username,
            'content': content.trim(),
            'timestamp': FieldValue.serverTimestamp(),
            'likes': 0,
            'deleted': false, // deleted初期値を追加
          });

      // postsドキュメントのcommentsカウントを増加
      await FirebaseFirestore.instance.collection('posts').doc(postId).update({
        'comments': FieldValue.increment(1),
      });

      // UIの状態を更新
      setState(() {
        commentTexts[postId] = '';
        final postIndex = posts.indexWhere((p) => p.firebasePid == postId);
        if (postIndex != -1) {
          posts[postIndex] = posts[postIndex].copyWith(
            comments: posts[postIndex].comments + 1,
          );
        }
      });

      // コメントリストを再読み込み
      await loadComments(postId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('コメントを投稿しました'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } on InappropriateContentException catch (e) {
      // 不適切単語が検出された場合（コメント用のダイアログ）
      if (mounted) {
        _showInappropriateWordsDialogForComment(e.foundWords);
      }
    } catch (e) {
      // その他のエラー
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('コメント投稿に失敗しました: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  // コメント用の不適切単語検出ダイアログ
  void _showInappropriateWordsDialogForComment(List<String> words) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: Row(
          children: const [
            Icon(Icons.warning_amber_rounded, color: Colors.orange),
            SizedBox(width: 8),
            Text(
              'コメントに不適切な単語があります',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '以下の単語が含まれています：',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 12),
            ...words.map(
              (word) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    const Icon(Icons.close, color: Colors.red, size: 16),
                    const SizedBox(width: 8),
                    Text(
                      word,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'コメント内容を修正してください。',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              '了解',
              style: TextStyle(color: Colors.indigoAccent),
            ),
          ),
        ],
      ),
    );
  }

  // コメント削除（論理削除に変更）
  Future<void> handleDeleteComment(String postId, String commentId) async {
    if (currentUser == null) return;

    try {
      // 論理削除実行
      await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc(commentId)
          .update({
            'deleted': true,
            'deleted_at': FieldValue.serverTimestamp(),
          });

      // postsドキュメントのcommentsカウントを減少
      await FirebaseFirestore.instance.collection('posts').doc(postId).update({
        'comments': FieldValue.increment(-1),
      });

      // UIの状態を更新
      setState(() {
        final postIndex = posts.indexWhere((p) => p.firebasePid == postId);
        if (postIndex != -1) {
          posts[postIndex] = posts[postIndex].copyWith(
            comments: posts[postIndex].comments - 1,
          );
        }
      });

      // コメントリストを再読み込み
      await loadComments(postId);

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('コメントを削除しました')));
      }
    } catch (e) {
      print('コメント削除エラー: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('コメントの削除に失敗しました')));
      }
    }
  }

  // コメントいいね
  Future<void> handleCommentLike(String postId, String commentId) async {
    if (currentUser == null) return;

    try {
      final likeRef = FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc(commentId)
          .collection('likes')
          .doc(currentUser!.firebaseUid);

      final commentRef = FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc(commentId);

      final likeDoc = await likeRef.get();

      if (likeDoc.exists) {
        await likeRef.delete();
        await commentRef.update({'likes': FieldValue.increment(-1)});
      } else {
        await likeRef.set({
          'firebaseUid': currentUser!.firebaseUid,
          'timestamp': FieldValue.serverTimestamp(),
        });
        await commentRef.update({'likes': FieldValue.increment(1)});
      }

      await loadComments(postId);
    } catch (e) {
      print('コメントいいねエラー: $e');
    }
  }

  // コメント表示切り替え
  void handleToggleComments(String postId) {
    setState(() {
      showComments[postId] = !(showComments[postId] ?? false);
    });

    if (showComments[postId] == true &&
        (postComments[postId] == null || postComments[postId]!.isEmpty)) {
      loadComments(postId);
    }
  }

  // 複数の投稿のreveal状態を一括取得
  Future<void> fetchUserRevealStates(List<Post> posts) async {
    if (currentUser == null) return;

    for (final post in posts) {
      userRevealStates[post.firebasePid] = await isRevealedByUser(
        post.firebasePid,
      );
    }
  }

  // 修正版：投稿削除機能 - FirebasePostServiceを使用
  Future<void> handleDeletePost(String postId) async {
    if (currentUser == null) {
      print('エラー: ユーザーが認証されていません');
      return;
    }

    try {
      // デバッグ用ログ
      print('削除リクエスト開始: postId=$postId, userId=${currentUser!.firebaseUid}');

      // FirebasePostService.deletePostを使用
      final success = await FirebasePostService.deletePost(
        postId,
        currentUser!.firebaseUid,
      );

      if (success) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('投稿が削除されました')));

        await refreshCurrentPosts(); // 投稿一覧を再取得
      }
    } catch (e) {
      print('削除エラー: $e');
      setState(() {
        error = '投稿の削除に失敗しました: $e';
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('削除に失敗しました: $e')));
    }
  }

  // 修正版：投稿更新機能
  Future<void> handleEditPost(String postId, String newContent) async {
    if (currentUser == null) {
      print('エラー: ユーザーが認証されていません');
      return;
    }

    if (newContent.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('投稿内容を入力してください')));
      return;
    }

    try {
      // デバッグ用ログ
      print('更新リクエスト開始: postId=$postId, userId=${currentUser!.firebaseUid}');
      print('更新内容: $newContent');

      final success = await FirebasePostService.updatePost(
        postId: postId,
        content: newContent.trim(),
        currentUserId: currentUser!.firebaseUid,
      );

      if (success) {
        setState(() {
          showEditForm[postId] = false;
          editingTexts[postId] = '';
        });

        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('投稿が更新されました')));

        await refreshCurrentPosts(); // 投稿一覧を再取得
      }
    } catch (e) {
      print('更新エラー: $e');
      setState(() {
        error = '投稿の更新に失敗しました: $e';
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('更新に失敗しました: $e')));
    }
  }

  Future<void> _handleBlockUser(String currentUid, String targetUid) async {
    try {
      await _authService.blockUser(currentUid, targetUid);

      // ブロックリストを更新
      setState(() {
        blockedUsers.add(targetUid);
        // 投稿リストからブロックしたユーザーの投稿を削除
        posts = posts.where((post) => post.firebaseUid != targetUid).toList();
      });

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('ユーザーをブロックしました')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('ブロックに失敗しました: $e')));
      }
    }
  }

  int getVotePercentage(Post post, String type) {
    final total = post.truthVotes + post.lieVotes;
    if (total == 0) return 0;
    return type == 'truth'
        ? ((post.truthVotes / total) * 100).round()
        : ((post.lieVotes / total) * 100).round();
  }

  // reveal状態を取得（簡略化された構造）
  Future<bool> isRevealedByUser(String postId) async {
    if (currentUser == null) return false;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('reveals')
          .doc(currentUser!.firebaseUid)
          .get();

      return doc.exists && doc.data()?['revealed'] == true;
    } catch (e) {
      print('Reveal状態取得エラー: $e');
      return false;
    }
  }

  // フィルタリングされた投稿を取得するメソッドを追加
  List<Post> _getFilteredPosts() {
    if (selectedCategory == 'all') {
      return posts;
    } else {
      return posts.where((post) => post.category == selectedCategory).toList();
    }
  }

  void _showPostBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _buildPostBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Column(
            children: [
              // Header
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1A202C), Color(0xFF2D3748)],
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.visibility,
                          color: Colors.indigoAccent,
                          size: 28,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Doubtly',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.indigoAccent,
                          ),
                        ),
                        const Spacer(),
                        if (isAdmin)
                          IconButton(
                            icon: const Icon(
                              Icons.admin_panel_settings,
                              color: Colors.redAccent,
                              size: 28,
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AdminDashboardPage(
                                    currentUser: currentUser!,
                                  ),
                                ),
                              );
                            },
                            tooltip: '管理者画面',
                          ),

                        //アプリ内お知らせ
                        StreamBuilder<QuerySnapshot>(
                          stream: FirebaseFirestore.instance
                              .collection('users')
                              .doc(currentUser!.firebaseUid)
                              .collection('notifications')
                              .where('read', isEqualTo: false)
                              .snapshots(),
                          builder: (context, snapshot) {
                            final unreadCount = snapshot.data?.docs.length ?? 0;

                            return IconButton(
                              icon: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  const Icon(
                                    Icons.notifications,
                                    color: Colors.orangeAccent,
                                    size: 28,
                                  ),
                                  if (unreadCount > 0)
                                    Positioned(
                                      right: -2,
                                      top: -2,
                                      child: Container(
                                        width: 10,
                                        height: 10,
                                        decoration: const BoxDecoration(
                                          color: Colors.red,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => NotificationListPage(
                                      currentUid: currentUser!.firebaseUid,
                                      onUserTap: (String userId) {
                                        // ユーザー名をタップした時の処理
                                        // そのユーザーのプロフィールページに移動
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => OtherUserProfilePage(
                                              targetUid: userId,
                                              currentUid:
                                                  currentUser!.firebaseUid,
                                              authService: _authService,
                                              onVote: handleVote,
                                              onLike: handleLike,
                                              onShare: handleShare,
                                              onBlockUser: _handleBlockUser,
                                              onAddComment: handleAddComment,
                                              onDeleteComment:
                                                  handleDeleteComment, // 追加
                                              onLikeComment:
                                                  handleCommentLike, // 追加
                                              postComments: postComments, // 追加
                                              onDeletePost: handleDeletePost,
                                              onEditPost: handleEditPost,
                                              getVotePercentage:
                                                  getVotePercentage,
                                              showComments: showComments,
                                              commentTexts: commentTexts,
                                              showEditForm: showEditForm,
                                              editingTexts: editingTexts,
                                              revealStates: revealStates,
                                              onUserTap: _navigateToUserProfile,
                                              onToggleComments:
                                                  handleToggleComments,
                                              onReportComment: _onReportComment,
                                              onCommentTextChanged:
                                                  (postId, text) {
                                                    setState(() {
                                                      commentTexts[postId] =
                                                          text;
                                                    });
                                                  },
                                              onToggleEditForm: (postId) {
                                                setState(() {
                                                  showEditForm[postId] =
                                                      !(showEditForm[postId] ??
                                                          false);
                                                  if (showEditForm[postId] ==
                                                      true) {
                                                    editingTexts[postId] = posts
                                                        .firstWhere(
                                                          (p) =>
                                                              p.firebasePid ==
                                                              postId,
                                                        )
                                                        .content;
                                                  }
                                                });
                                              },
                                              onEditTextChanged:
                                                  (postId, text) {
                                                    setState(() {
                                                      editingTexts[postId] =
                                                          text;
                                                    });
                                                  },
                                              onReportPost: _onReportPost,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                );
                              },
                              tooltip: '通知',
                            );
                          },
                        ),

                        IconButton(
                          icon: const Icon(
                            Icons.brightness_5,
                            color: Colors.indigoAccent,
                            size: 28,
                          ),
                          onPressed: () => setState(() => showProfile = true),
                          tooltip: 'プロフィールを表示',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Content
              Expanded(
                child: currentUser == null
                    ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 16),
                            Text(
                              '初期化中...',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ],
                        ),
                      )
                    : IndexedStack(
                        index: activeMainTab,
                        children: [
                          buildTimelineTab(),
                          buildSearchTab(),
                          buildRankingTab(),
                          buildProfileTab(),
                        ],
                      ),
              ),
            ],
          ),
          // 既存のError Toast, Loading Overlay, Profile Modal...
          if (error != null)
            Positioned(
              top: 50,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Colors.red, Colors.redAccent],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        error!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => error = null),
                      child: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          if (loading)
            Container(
              color: Colors.black54,
              child: const Center(child: CircularProgressIndicator()),
            ),
          if (showProfile) buildProfileModal(),
        ],
      ),
      // Bottom Navigation Bar
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A202C), Color(0xFF2D3748)],
          ),
        ),
        child: BottomNavigationBar(
          currentIndex: activeMainTab,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.transparent,
          elevation: 0,
          selectedItemColor: Colors.indigoAccent,
          unselectedItemColor: isFirstTime
              ? Colors.grey.withOpacity(0.5)
              : Colors.grey,
          selectedFontSize: 12,
          unselectedFontSize: 12,
          items: [
            BottomNavigationBarItem(
              icon: Icon(
                Icons.home,
                color: isFirstTime ? Colors.indigoAccent : null,
              ),
              label: 'タイムライン',
            ),
            BottomNavigationBarItem(
              icon: Icon(
                Icons.search,
                color: isFirstTime ? Colors.grey.withOpacity(0.5) : null,
              ),
              label: '検索',
            ),
            BottomNavigationBarItem(
              icon: Icon(
                Icons.leaderboard,
                color: isFirstTime ? Colors.grey.withOpacity(0.5) : null,
              ),
              label: 'ランキング',
            ),
            BottomNavigationBarItem(
              icon: Icon(
                Icons.person,
                color: isFirstTime ? Colors.grey.withOpacity(0.5) : null,
              ),
              label: 'プロフィール',
            ),
          ],
          onTap: (index) {
            if (isFirstTime && index != 0) {
              // チュートリアル中は他のタブに移動できない
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('チュートリアル中は他のタブに移動できません'),
                  duration: Duration(seconds: 2),
                ),
              );
            } else {
              setState(() {
                activeMainTab = index;
              });
            }
          },
        ),
      ),
    );
  }

  Widget buildProfileTab() {
    return ProfileTab(
      currentUser: currentUser!,
      onVote: handleVote,
      onLike: handleLike,
      onShare: handleShare,
      onReportComment: _onReportComment,
      onBlockUser: _handleBlockUser,
      onAddComment: handleAddComment,
      onDeleteComment: handleDeleteComment, // 追加
      onLikeComment: handleCommentLike, // 追加
      postComments: postComments, // 追加
      onDeletePost: handleDeletePost,
      onEditPost: handleEditPost,
      getVotePercentage: getVotePercentage,
      showComments: showComments,
      commentTexts: commentTexts,
      showEditForm: showEditForm,
      editingTexts: editingTexts,
      revealStates: revealStates,
      onUserTap: (uid) => _navigateToUserProfile(uid),
      onToggleComments: handleToggleComments,
      onCommentTextChanged: (postId, text) {
        setState(() {
          commentTexts[postId] = text;
        });
      },
      onToggleEditForm: (postId) {
        setState(() {
          showEditForm[postId] = !(showEditForm[postId] ?? false);
          if (showEditForm[postId] == true) {
            editingTexts[postId] = posts
                .firstWhere((p) => p.firebasePid == postId)
                .content;
          }
        });
      },
      onEditTextChanged: (postId, text) {
        setState(() {
          editingTexts[postId] = text;
        });
      },
      onReportPost: _onReportPost,
    );
  }

  Widget buildSearchTab() {
    return SearchTab(
      currentUser: currentUser!,
      posts: _getFilteredPosts(), // フィルタリングされた投稿リストを渡す
      categories: categories, // カテゴリリストを渡す
      selectedCategory: selectedCategory, // 現在選択中のカテゴリを渡す
      onCategoryChanged: (category) {
        // カテゴリ変更のコールバック
        setState(() => selectedCategory = category);
        refreshCurrentPosts();
      },
      // 投稿関連のコールバック関数を渡す
      onVote: (postId, voteType) async {
        await handleVote(postId, voteType);

        // データ更新後、SearchTabにも最新データを反映
        await refreshCurrentPosts();

        setState(() {
          revealStates[postId] = true;
        });
      },
      onLike: (postId) async {
        print('SearchTab onLike called for postId: $postId');

        await handleLike(postId);

        // より確実な状態更新
        await refreshCurrentPosts();

        // SearchTabに最新データを確実に渡すため、再構築を強制
        setState(() {
          // 必要に応じて特定の状態も更新
        });
      },
      onShare: handleShare,
      onAddComment: handleAddComment,
      onDeleteComment: handleDeleteComment, // 追加
      onReportComment: _onReportComment,
      onLikeComment: handleCommentLike, // 追加
      postComments: postComments, // 追加
      onDeletePost: handleDeletePost,
      onEditPost: handleEditPost,
      getVotePercentage: getVotePercentage,
      showComments: showComments,
      commentTexts: commentTexts,
      showEditForm: showEditForm,
      editingTexts: editingTexts,
      revealStates: revealStates,
      onBlockUser: _handleBlockUser,
      onUserTap: (userFirebaseUid) {
        _navigateToUserProfile(userFirebaseUid);
      },
      onToggleComments: handleToggleComments,
      onCommentTextChanged: (postId, text) {
        setState(() {
          commentTexts[postId] = text;
        });
      },
      onToggleEditForm: (postId) {
        setState(() {
          showEditForm[postId] = !(showEditForm[postId] ?? false);
          if (showEditForm[postId] == true) {
            editingTexts[postId] = posts
                .firstWhere((p) => p.firebasePid == postId)
                .content;
          }
        });
      },
      onEditTextChanged: (postId, text) {
        setState(() {
          editingTexts[postId] = text;
        });
      },
      onReportPost: _onReportPost,
    );
  }

  // RefreshIndicatorを使用したプルリフレッシュ版（オプション）
  Widget buildTimelineTab() {
    final filteredPosts = isFirstTime ? tutorialPosts : _getFilteredPosts();

    // 通常時で投稿が空の場合のみfetchを実行

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Column(
            children: [
              // カテゴリフィルター（チュートリアル中は無効化）
              Container(
                padding: const EdgeInsets.all(16),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: categories.map((category) {
                      final isSelected = selectedCategory == category['value'];
                      return GestureDetector(
                        onTap: isFirstTime
                            ? null
                            : () {
                                setState(
                                  () => selectedCategory = category['value']!,
                                );
                                refreshCurrentPosts();
                              },
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            gradient: isSelected
                                ? const LinearGradient(
                                    colors: [
                                      Colors.indigoAccent,
                                      Colors.purpleAccent,
                                    ],
                                  )
                                : null,
                            color: isSelected ? null : const Color(0xFF2D3748),
                            borderRadius: BorderRadius.circular(20),
                            // チュートリアル中は半透明に
                            border: isFirstTime
                                ? Border.all(
                                    color: Colors.grey.withOpacity(0.3),
                                  )
                                : null,
                          ),
                          child: Text(
                            category['label']!,
                            style: TextStyle(
                              color: isFirstTime
                                  ? Colors.grey.withOpacity(0.5)
                                  : (isSelected ? Colors.white : Colors.grey),
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              // 投稿リスト
              Expanded(
                child: filteredPosts.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 80,
                              height: 80,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.indigoAccent,
                                    Colors.purpleAccent,
                                  ],
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.visibility,
                                color: Colors.white,
                                size: 40,
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'まだ投稿がありません',
                              style: TextStyle(color: Colors.grey),
                            ),
                            const SizedBox(height: 24),
                            ElevatedButton(
                              onPressed: () => _showPostBottomSheet(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.indigoAccent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 32,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text('最初の投稿をしてみましょう！'),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: isFirstTime ? () async {} : _handleRefresh,
                        color: Colors.indigoAccent,
                        child: ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(16),
                          itemCount: filteredPosts.length,
                          itemBuilder: (context, index) => PostCard(
                            post: filteredPosts[index],
                            currentUserFirebaseUid: currentUser?.firebaseUid,
                            onVote: isFirstTime
                                ? handleTutorialVote
                                : handleVote,
                            onLike: isFirstTime
                                ? handleTutorialLike
                                : handleLike,
                            onShare: isFirstTime
                                ? (_) {}
                                : handleShare, // シェアは無効化のまま
                            onAddComment: isFirstTime
                                ? (_, __) {}
                                : handleAddComment,
                            onDeletePost: isFirstTime
                                ? (_) {}
                                : handleDeletePost,
                            onEditPost: isFirstTime
                                ? (_, __) {}
                                : handleEditPost,
                            getVotePercentage: getVotePercentage,
                            showComments: showComments,
                            commentTexts: commentTexts,
                            showEditForm: showEditForm,
                            editingTexts: editingTexts,
                            revealStates: revealStates,
                            onBlockUser: _handleBlockUser,
                            onReportComment: _onReportComment,
                            onDeleteComment: isFirstTime
                                ? (_, __) {}
                                : handleDeleteComment,
                            onLikeComment: isFirstTime
                                ? (_, __) {}
                                : handleCommentLike,
                            postComments: postComments,
                            onUserTap: isFirstTime
                                ? (_) {}
                                : (userFirebaseUid) {
                                    _navigateToUserProfile(userFirebaseUid);
                                  },
                            onToggleComments: isFirstTime
                                ? (_) {}
                                : handleToggleComments,
                            onCommentTextChanged: isFirstTime
                                ? (_, __) {}
                                : (postId, text) {
                                    setState(() {
                                      commentTexts[postId] = text;
                                    });
                                  },
                            onToggleEditForm: isFirstTime
                                ? (_) {}
                                : (postId) {
                                    setState(() {
                                      showEditForm[postId] =
                                          !(showEditForm[postId] ?? false);
                                      if (showEditForm[postId] == true) {
                                        editingTexts[postId] = posts
                                            .firstWhere(
                                              (p) => p.firebasePid == postId,
                                            )
                                            .content;
                                      }
                                    });
                                  },
                            onEditTextChanged: isFirstTime
                                ? (_, __) {}
                                : (postId, text) {
                                    setState(() {
                                      editingTexts[postId] = text;
                                    });
                                  },
                            onReportPost: _onReportPost,
                          ),
                        ),
                      ),
              ),
            ],
          ),
          // チュートリアルオーバーレイ
          if (showTutorial) _buildTutorialOverlay(),
          // チュートリアルステップガイド
          _buildTutorialSteps(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: isFirstTime ? null : _showPostBottomSheet,
        backgroundColor: isFirstTime
            ? Colors.grey.withOpacity(0.5)
            : Colors.indigoAccent,
        child: Icon(Icons.add, color: isFirstTime ? Colors.grey : Colors.white),
      ),
    );
  }

  Future<void> _handleRefresh() async {
    if (_isRefreshing) return;

    _isRefreshing = true;
    try {
      await fetchNewerPosts();
    } finally {
      _isRefreshing = false;
    }
  }

  Widget _buildPostBottomSheet() {
    return StatefulBuilder(
      builder: (context, setModalState) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.8,
          decoration: const BoxDecoration(
            color: Color(0xFF1A202C),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: Column(
            children: [
              // ドラッグハンドル
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // ヘッダー
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text(
                        'キャンセル',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                    const Text(
                      '新しい投稿',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextButton(
                      onPressed: newPost.trim().isEmpty
                          ? null
                          : () {
                              submitPost();
                              Navigator.pop(context);
                            },
                      child: Text(
                        '投稿',
                        style: TextStyle(
                          color: newPost.trim().isEmpty
                              ? Colors.grey
                              : Colors.indigoAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.grey, height: 1),
              // 投稿フォーム
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // カテゴリ選択
                      const Text(
                        'カテゴリを選択:',
                        style: TextStyle(fontSize: 14, color: Colors.grey),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2D3748),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: DropdownButton<String>(
                          value: postCategory,
                          isExpanded: true,
                          underline: Container(),
                          dropdownColor: const Color(0xFF2D3748),
                          items: categories
                              .where((category) => category['value'] != 'all')
                              .map(
                                (category) => DropdownMenuItem(
                                  value: category['value'],
                                  child: Text(category['label']!),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            setModalState(() => postCategory = value!);
                          },
                        ),
                      ),
                      const SizedBox(height: 24),

                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text('投稿の真偽を選択：', style: TextStyle(fontSize: 16)),
                          SizedBox(width: 4),
                          GestureDetector(
                            onTap: () {
                              // 必要に応じてモーダルを開く
                              showDialog(
                                context: context,
                                builder: (_) => AlertDialog(
                                  title: Text('投稿の構造について'),
                                  content: Text(
                                    '・もし嘘をつくのであれば解説に「嘘のであること」を明記してください\n'
                                    '・投稿と解説を組み合わせて理解するときに誤解を招く投稿は禁止です\n・このSNSでは、基本人力によるモデレーション体制を整えています\n・すべての投稿は監視されており、虚偽・不適切な内容が検出された場合は削除または制限されることがあります。\n・利用規約に違反する投稿は予告なく対応されます。',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: Text('閉じる'),
                                    ),
                                  ],
                                ),
                              );
                            },
                            child: Icon(Icons.info_outline, color: Colors.grey),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                if (postType != 'truth') {
                                  setModalState(() {
                                    postType = 'truth';
                                  });
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  gradient: postType == 'truth'
                                      ? const LinearGradient(
                                          colors: [Colors.green, Colors.teal],
                                        )
                                      : null,
                                  color: postType != 'truth'
                                      ? const Color(0xFF2D3748)
                                      : null,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '真実を投稿',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: postType == 'truth'
                                        ? Colors.white
                                        : Colors.grey,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                if (postType != 'lie') {
                                  setModalState(() {
                                    postType = 'lie';
                                  });
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  gradient: postType == 'lie'
                                      ? const LinearGradient(
                                          colors: [
                                            Colors.red,
                                            Colors.redAccent,
                                          ],
                                        )
                                      : null,
                                  color: postType != 'lie'
                                      ? const Color(0xFF2D3748)
                                      : null,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '嘘を投稿',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: postType == 'lie'
                                        ? Colors.white
                                        : Colors.grey,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // 投稿内容入力
                      TextField(
                        onChanged: (value) {
                          setModalState(() {
                            newPost = value;
                          });
                        },
                        decoration: InputDecoration(
                          hintText:
                              '「嘘」投稿は、その虚構性と意図を解説に明記してください。\n事実に見せかけた虚偽投稿は削除される可能性があります。',
                          hintStyle: const TextStyle(color: Colors.grey),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: Colors.grey.withOpacity(0.3),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: Colors.indigoAccent,
                            ),
                          ),
                          filled: true,
                          fillColor: const Color(0xFF2D3748),
                        ),
                        maxLines: 4,
                        maxLength: 280,
                        autofocus: true,
                      ),
                      const SizedBox(height: 16),

                      // 解説
                      TextField(
                        onChanged: (value) =>
                            setModalState(() => newExp = value),
                        decoration: InputDecoration(
                          hintText: 'もしあれば、解説などを示してください',
                          hintStyle: const TextStyle(color: Colors.grey),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: Colors.grey.withOpacity(0.3),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: Colors.indigoAccent,
                            ),
                          ),
                          filled: true,
                          fillColor: const Color(0xFF2D3748),
                        ),
                        maxLines: 4,
                        maxLength: 140,
                        autofocus: true,
                      ),
                      const SizedBox(height: 16),

                      // コメント入力（正解/不正解）
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '正解時のコメント:',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                GestureDetector(
                                  onTap: currentUser?.isPremiumUser != true
                                      ? () {
                                          // プレミアムでない場合のダイアログ表示
                                          showDialog(
                                            context: context,
                                            builder: (BuildContext context) {
                                              return AlertDialog(
                                                title: const Text('プレミアム機能'),
                                                content: const Text(
                                                  'この機能を利用するにはサブスクリプションに登録してください。',
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.of(
                                                          context,
                                                        ).pop(),
                                                    child: const Text('閉じる'),
                                                  ),
                                                  if (currentUser
                                                          ?.isPremiumUser !=
                                                      true)
                                                    ElevatedButton(
                                                      onPressed: () {
                                                        Navigator.pop(context);
                                                        showSubscriptionRegistrationDialog();
                                                      },
                                                      style:
                                                          ElevatedButton.styleFrom(
                                                            backgroundColor:
                                                                Colors.amber,
                                                            foregroundColor:
                                                                Colors.black,
                                                          ),
                                                      child: const Text(
                                                        'プレミアムに登録',
                                                      ),
                                                    ),
                                                ],
                                              );
                                            },
                                          );
                                        }
                                      : null,
                                  child: AbsorbPointer(
                                    absorbing:
                                        currentUser?.isPremiumUser != true,
                                    child: Opacity(
                                      opacity:
                                          currentUser?.isPremiumUser == true
                                          ? 1.0
                                          : 0.6,
                                      child: TextField(
                                        controller: _tCommentController,
                                        enabled:
                                            currentUser?.isPremiumUser == true,
                                        onChanged:
                                            currentUser?.isPremiumUser == true
                                            ? (value) {
                                                setModalState(() {
                                                  newTComment = value.isNotEmpty
                                                      ? value
                                                      : 'うまく見抜けましたね';
                                                });
                                              }
                                            : null,
                                        decoration: InputDecoration(
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            borderSide: BorderSide(
                                              color:
                                                  currentUser?.isPremiumUser ==
                                                      true
                                                  ? Colors.grey.withOpacity(0.3)
                                                  : Colors.grey.withOpacity(
                                                      0.1,
                                                    ),
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            borderSide: BorderSide(
                                              color:
                                                  currentUser?.isPremiumUser ==
                                                      true
                                                  ? Colors.indigoAccent
                                                  : Colors.grey,
                                            ),
                                          ),
                                          filled: true,
                                          fillColor:
                                              currentUser?.isPremiumUser == true
                                              ? const Color(0xFF2D3748)
                                              : Colors.grey.withOpacity(0.1),
                                          suffixIcon:
                                              currentUser?.isPremiumUser != true
                                              ? const Icon(
                                                  Icons.lock,
                                                  color: Colors.grey,
                                                  size: 20,
                                                )
                                              : null,
                                        ),
                                        maxLines: 4,
                                        maxLength: 24,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '不正解時のコメント:',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                GestureDetector(
                                  onTap: currentUser?.isPremiumUser != true
                                      ? () {
                                          // プレミアムでない場合のダイアログ表示
                                          showDialog(
                                            context: context,
                                            builder: (BuildContext context) {
                                              return AlertDialog(
                                                title: const Text('プレミアム機能'),
                                                content: const Text(
                                                  'この機能を利用するにはサブスクリプションに登録してください。',
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.of(
                                                          context,
                                                        ).pop(),
                                                    child: const Text('閉じる'),
                                                  ),
                                                  TextButton(
                                                    onPressed: () {
                                                      Navigator.of(
                                                        context,
                                                      ).pop();
                                                      // サブスクリプション画面への遷移
                                                      // Navigator.push(context, MaterialPageRoute(...));
                                                    },
                                                    child: const Text('登録する'),
                                                  ),
                                                ],
                                              );
                                            },
                                          );
                                        }
                                      : null,
                                  child: AbsorbPointer(
                                    absorbing:
                                        currentUser?.isPremiumUser != true,
                                    child: Opacity(
                                      opacity:
                                          currentUser?.isPremiumUser == true
                                          ? 1.0
                                          : 0.6,
                                      child: TextField(
                                        controller: _lCommentController,
                                        enabled:
                                            currentUser?.isPremiumUser == true,
                                        onChanged:
                                            currentUser?.isPremiumUser == true
                                            ? (value) {
                                                setModalState(() {
                                                  newLComment = value.isNotEmpty
                                                      ? value
                                                      : '騙されましたね';
                                                });
                                              }
                                            : null,
                                        decoration: InputDecoration(
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            borderSide: BorderSide(
                                              color:
                                                  currentUser?.isPremiumUser ==
                                                      true
                                                  ? Colors.grey.withOpacity(0.3)
                                                  : Colors.grey.withOpacity(
                                                      0.1,
                                                    ),
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            borderSide: BorderSide(
                                              color:
                                                  currentUser?.isPremiumUser ==
                                                      true
                                                  ? Colors.indigoAccent
                                                  : Colors.grey,
                                            ),
                                          ),
                                          filled: true,
                                          fillColor:
                                              currentUser?.isPremiumUser == true
                                              ? const Color(0xFF2D3748)
                                              : Colors.grey.withOpacity(0.1),
                                          suffixIcon:
                                              currentUser?.isPremiumUser != true
                                              ? const Icon(
                                                  Icons.lock,
                                                  color: Colors.grey,
                                                  size: 20,
                                                )
                                              : null,
                                        ),
                                        maxLines: 4,
                                        maxLength: 24,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget buildRankingTab() {
    return Column(
      children: [
        // カテゴリ選択
        Container(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: categories.map((category) {
                final isSelected = selectedCategory == category['value'];
                return GestureDetector(
                  onTap: () => _onCategoryChanged(category['value']!),
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: isSelected
                          ? const LinearGradient(
                              colors: [
                                Colors.indigoAccent,
                                Colors.purpleAccent,
                              ],
                            )
                          : null,
                      color: isSelected ? null : const Color(0xFF2D3748),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      category['label']!,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.grey,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        // 時間範囲選択
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: durations.map((d) {
              final isSelected = selectedDuration == d['value'];
              return GestureDetector(
                onTap: () {
                  setState(() => selectedDuration = d['value']!);
                  fetchRankings();
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    gradient: isSelected
                        ? const LinearGradient(
                            colors: [Colors.indigoAccent, Colors.purpleAccent],
                          )
                        : null,
                    color: isSelected ? null : const Color(0xFF2D3748),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    d['label']!,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.grey,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        // 投稿リスト（タイムライン形式 + 投票・いいねなど対応）
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: rankings.length,
                  itemBuilder: (context, index) {
                    final ranking = rankings[index];
                    final post = convertRankingToPost(ranking);
                    _getOrCreateCommentController(post.firebasePid);
                    return PostCard(
                      post: post,
                      currentUserFirebaseUid: currentUser?.firebaseUid,
                      onVote: (postId, voteType) async {
                        try {
                          await handleVote(postId, voteType);

                          setState(() {
                            // 🔥 修正: rankingsデータの投票数とユーザー投票状態を正しく更新
                            final index = rankings.indexWhere(
                              (r) => r['firebase_pid'] == postId,
                            );
                            if (index != -1) {
                              final currentTruthVotes =
                                  rankings[index]['truth_votes'] ?? 0;
                              final currentLieVotes =
                                  rankings[index]['lie_votes'] ?? 0;
                              final previousVote = rankings[index]['user_vote'];

                              // 前の投票を取り消し
                              if (previousVote == 'truth') {
                                rankings[index]['truth_votes'] = max(
                                  0,
                                  currentTruthVotes - 1,
                                );
                              } else if (previousVote == 'lie') {
                                rankings[index]['lie_votes'] = max(
                                  0,
                                  currentLieVotes - 1,
                                );
                              }

                              // 新しい投票を追加（同じ投票の場合は取り消し）
                              if (previousVote == voteType) {
                                rankings[index]['user_vote'] = null;
                              } else {
                                rankings[index]['user_vote'] = voteType;
                                if (voteType == 'truth') {
                                  rankings[index]['truth_votes'] =
                                      (rankings[index]['truth_votes'] ?? 0) + 1;
                                } else if (voteType == 'lie') {
                                  rankings[index]['lie_votes'] =
                                      (rankings[index]['lie_votes'] ?? 0) + 1;
                                }
                              }
                            }

                            // 🔥 revealStates を更新（投票後は常にreveal状態）
                            revealStates[postId] = true;
                          });
                        } catch (e) {
                          print('投票エラー: $e');
                          // エラー処理（ユーザーに通知など）
                        }
                      },
                      onLike: (postId) async {
                        try {
                          await handleLike(postId);

                          setState(() {
                            // 🔥 修正: rankingsデータのlike状態を正しく更新
                            final rankingIndex = rankings.indexWhere(
                              (r) => r['firebase_pid'] == postId,
                            );
                            if (rankingIndex != -1) {
                              final currentLiked =
                                  rankings[rankingIndex]['user_liked'] ?? false;
                              final currentLikes =
                                  rankings[rankingIndex]['likes'] ?? 0;

                              rankings[rankingIndex]['user_liked'] =
                                  !currentLiked;
                              rankings[rankingIndex]['likes'] = currentLiked
                                  ? max(0, currentLikes - 1)
                                  : currentLikes + 1;
                            }

                            // 🔥 修正: postsデータも更新（存在する場合）
                            final postIndex = posts.indexWhere(
                              (p) => p.firebasePid == postId,
                            );
                            if (postIndex != -1) {
                              final oldPost = posts[postIndex];
                              final newLikedState = !oldPost.userLiked;
                              final newLikesCount = newLikedState
                                  ? oldPost.likes + 1
                                  : max(0, oldPost.likes - 1);

                              posts[postIndex] = Post(
                                firebasePid: oldPost.firebasePid,
                                firebaseUid: oldPost.firebaseUid,
                                username: oldPost.username,
                                revealed: oldPost.revealed,
                                photoURL: oldPost.photoURL,
                                content: oldPost.content,
                                category: oldPost.category,
                                timestamp: oldPost.timestamp,
                                truthVotes: oldPost.truthVotes,
                                lieVotes: oldPost.lieVotes,
                                likes: newLikesCount,
                                comments: oldPost.comments,
                                shares: oldPost.shares,
                                userVote: oldPost.userVote,
                                userLiked: newLikedState,
                                actualTruth: oldPost.actualTruth,
                                truthComment: oldPost.truthComment,
                                lieComment: oldPost.lieComment,
                                explanation: oldPost.explanation,
                                deleted: oldPost.deleted,
                                isPremium: oldPost.isPremium,
                                anonymousId: oldPost.anonymousId,
                              );
                            }
                          });
                        } catch (e) {
                          print('いいねエラー: $e');
                          // エラー処理
                        }
                      },
                      onShare: handleShare,
                      onBlockUser: _handleBlockUser,
                      onAddComment: handleAddComment,
                      onDeleteComment: handleDeleteComment, // 追加
                      onLikeComment: handleCommentLike, // 追加
                      onReportComment: _onReportComment,
                      postComments: postComments, // 追加
                      onDeletePost: (postId) async {
                        await handleDeletePost(postId);
                        // 削除後にランキングデータからも除去
                        setState(() {
                          rankings.removeWhere(
                            (r) => r['firebase_pid'] == postId,
                          );
                        });
                      },
                      onEditPost: (postId, content) async {
                        await handleEditPost(postId, content);
                        // 編集後にランキングデータも更新
                        setState(() {
                          final rankingIndex = rankings.indexWhere(
                            (r) => r['firebase_pid'] == postId,
                          );
                          if (rankingIndex != -1) {
                            rankings[rankingIndex]['content'] = content;
                          }
                        });
                      },
                      getVotePercentage: getVotePercentage,
                      showComments: showComments,
                      commentTexts: commentTexts,
                      showEditForm: showEditForm,
                      editingTexts: editingTexts,
                      revealStates: revealStates,
                      onUserTap: _navigateToUserProfile,
                      onToggleComments: handleToggleComments,
                      onCommentTextChanged: (postId, text) {
                        setState(() => commentTexts[postId] = text);
                      },
                      onToggleEditForm: (postId) {
                        setState(() {
                          showEditForm[postId] =
                              !(showEditForm[postId] ?? false);
                          if (showEditForm[postId] == true) {
                            editingTexts[postId] = posts
                                .firstWhere(
                                  (p) => p.firebasePid == postId,
                                  orElse: () => post,
                                )
                                .content;
                          }
                        });
                      },
                      onEditTextChanged: (postId, text) {
                        setState(() => editingTexts[postId] = text);
                      },
                      onReportPost: _onReportPost,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Post convertRankingToPost(Map<String, dynamic> data) {
    return Post(
      firebasePid: data['firebase_pid'] ?? '',
      content: data['content'] ?? '',
      explanation: data['explanation'],
      truthComment: data['truth_comment'],
      lieComment: data['lie_comment'],
      actualTruth: data['actual_truth'] ?? false,
      timestamp: data['timestamp'] ?? Timestamp.now(),
      username: data['username'] ?? 'Unknown User',
      firebaseUid: data['firebase_uid'] ?? '',
      category: data['category'] ?? 'その他',
      truthVotes: data['truth_votes'] ?? 0,
      lieVotes: data['lie_votes'] ?? 0,
      comments: data['comments'] ?? 0,
      likes: data['likes'] ?? 0,
      shares: data['shares'] ?? 0,
      userVote: data['user_vote'], // 🔥 修正: データから正しく取得
      userLiked: data['user_liked'] ?? false, // 🔥 修正: データから正しく取得
      revealed:
          data['revealed'] ??
          revealStates[data['firebase_pid']] ??
          false, // 🔥 修正: ローカル状態も参照
      deleted: data['deleted'] ?? false,
      photoURL: data['photoURL'] ?? '',
      isPremium: data['is_premium'] ?? false,
      anonymousId: data['anonymous_id'] ?? '',
    );
  }

  // アカウント削除確認ダイアログ
  void showDeleteAccountDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1A202C),
          title: const Text('アカウント削除', style: TextStyle(color: Colors.white)),
          content: const Text(
            'アカウントを削除すると、すべてのデータが永久に失われます。\n\nこの操作は取り消すことができません。\n\n本当に削除しますか？',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('キャンセル', style: TextStyle(color: Colors.grey)),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                handleDeleteAccount();
              },
              child: const Text('削除する', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  // 🔥 新規追加: コメント関連の状態管理を改善
  // PostCardにコメントを渡す前に、ランキング用のコメントデータを取得・管理
  Future<void> _loadCommentsForRankings() async {
    if (currentUser?.firebaseUid == null) return;

    try {
      for (final ranking in rankings) {
        final postId = ranking['firebase_pid'] as String?;
        if (postId != null && !postComments.containsKey(postId)) {
          // コメントを取得（ユーザーのいいね状態も含む）
          final comments =
              await FirebaseCommentService.getCommentsWithLikeStatus(
                postId,
                currentUser!.firebaseUid,
              );

          setState(() {
            postComments[postId] = comments;
          });
        }
      }
    } catch (e) {
      print('ランキング用コメント取得エラー: $e');
    }
  }

  // 🔥 修正版: fetchRankingsを呼び出すカテゴリ/期間変更時の処理
  void _onCategoryChanged(String newCategory) {
    setState(() => selectedCategory = newCategory);
    fetchRankings().then((_) {
      // ランキング取得後にコメントも読み込み
      _loadCommentsForRankings();
    });
  }

  // アカウント削除処理
  Future<void> handleDeleteAccount() async {
    try {
      setState(() => loading = true);

      final success = await _authService.deleteAccount();

      if (success) {
        // 削除成功
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('アカウントが削除されました'),
            backgroundColor: Colors.green,
          ),
        );

        // ログイン画面に遷移（アプリの構成に応じて調整）
        // Navigator.of(context).pushReplacementNamed('/login');
      } else {
        // 再認証が必要な場合
        showReauthenticationDialog();
      }
    } on firebase_auth.FirebaseAuthException catch (e) {
      String errorMessage = 'アカウント削除に失敗しました';

      switch (e.code) {
        case 'requires-recent-login':
          showReauthenticationDialog();
          return;
        case 'network-request-failed':
          errorMessage = 'ネットワークエラーが発生しました';
          break;
        default:
          errorMessage = 'エラー: ${e.message}';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage), backgroundColor: Colors.red),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('予期しないエラーが発生しました: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() => loading = false);
    }
  }

  // 再認証ダイアログ表示
  void showReauthenticationDialog() {
    final TextEditingController passwordController = TextEditingController();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1A202C),
          title: const Text('再認証が必要です', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'アカウント削除のため、パスワードの再入力が必要です。',
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: passwordController,
                obscureText: true,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'パスワード',
                  labelStyle: TextStyle(color: Colors.grey),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Colors.grey),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Colors.blue),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('キャンセル', style: TextStyle(color: Colors.grey)),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await handleReauthenticationAndDelete(passwordController.text);
              },
              child: const Text('認証して削除', style: TextStyle(color: Colors.red)),
            ),
            // Googleサインインユーザーの場合
            if (currentUser != null &&
                _authService.currentUser?.providerData.any(
                      (info) => info.providerId == 'google.com',
                    ) ==
                    true)
              TextButton(
                onPressed: () async {
                  Navigator.of(context).pop();
                  await handleGoogleReauthenticationAndDelete();
                },
                child: const Text(
                  'Googleで再認証',
                  style: TextStyle(color: Colors.blue),
                ),
              ),
          ],
        );
      },
    );
  }

  // 1. 投稿通報用の関数（既存のコメント通報と同様の構造）
  void _onReportPost(String postId, String reason) async {
    final currentUser = firebase_auth.FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    // 通報済みチェック
    final hasReported = await FirebasePostService.hasUserReportedPost(
      postId: postId,
      userId: currentUser.uid,
    );

    if (hasReported) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('この投稿は既に通報済みです。')));
      return;
    }

    final success = await FirebasePostService.reportPost(
      postId: postId,
      reporterId: currentUser.uid,
      reason: reason,
    );

    if (success) {
      // 通報成功時の処理
      print('投稿通報成功');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('通報を受け付けました。ご協力ありがとうございます。')),
      );
    } else {
      // エラー処理
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('通報に失敗しました。もう一度お試しください。')));
    }
  }

  void _onReportComment(String postId, String commentId, String reason) async {
    final currentUser = firebase_auth.FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    final success = await FirebaseCommentService.reportComment(
      postId: postId,
      commentId: commentId,
      reporterId: currentUser.uid,
      reason: reason,
    );

    if (success) {
      // 通報成功時の処理
      print('コメント通報成功');
    } else {
      // エラー処理
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('通報に失敗しました。もう一度お試しください。')));
    }
  }

  // パスワード再認証後の削除処理
  Future<void> handleReauthenticationAndDelete(String password) async {
    try {
      setState(() => loading = true);

      final reauthSuccess = await _authService.reauthenticateUser(password);

      if (reauthSuccess) {
        final deleteSuccess = await _authService.deleteAccount();

        if (deleteSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('アカウントが削除されました'),
              backgroundColor: Colors.green,
            ),
          );
          // ログイン画面に遷移
        } else {
          throw Exception('アカウント削除に失敗しました');
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('パスワードが正しくありません'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('エラーが発生しました: $e'), backgroundColor: Colors.red),
      );
    } finally {
      setState(() => loading = false);
    }
  }

  // Google再認証後の削除処理
  Future<void> handleGoogleReauthenticationAndDelete() async {
    try {
      setState(() => loading = true);

      final reauthSuccess = await _authService.reauthenticateWithGoogle();

      if (reauthSuccess) {
        final deleteSuccess = await _authService.deleteAccount();

        if (deleteSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('アカウントが削除されました'),
              backgroundColor: Colors.green,
            ),
          );
          // ログイン画面に遷移
        } else {
          throw Exception('アカウント削除に失敗しました');
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Google認証に失敗しました'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('エラーが発生しました: $e'), backgroundColor: Colors.red),
      );
    } finally {
      setState(() => loading = false);
    }
  }

  // ログイン時に未読の重要な通知をチェックして表示
  Future<void> _checkAndShowImportantNotifications() async {
    if (currentUser == null) return;

    try {
      final unreadImportantNotifications =
          await NotificationServiceglobal.getUnreadImportantNotifications(
            currentUser!.firebaseUid,
          );

      if (unreadImportantNotifications.isNotEmpty && mounted) {
        // 重要な通知がある場合、ダイアログで表示
        _showImportantNotificationsDialog(unreadImportantNotifications);
      }
    } catch (e) {
      print('重要通知チェックエラー: $e');
    }
  }

  // 重要通知を表示するダイアログ
  void _showImportantNotificationsDialog(
    List<AppNotificationall> notifications,
  ) {
    showDialog(
      context: context,
      barrierDismissible: false, // 重要通知なので背景タップで閉じられないようにする
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2D3748),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              const Icon(Icons.campaign, color: Colors.orangeAccent, size: 28),
              const SizedBox(width: 8),
              const Text(
                '運営からの重要なお知らせ',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orangeAccent, width: 1),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: Colors.orangeAccent,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${notifications.length}件の重要なお知らせがあります',
                          style: const TextStyle(
                            color: Colors.orangeAccent,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxHeight: 300, // 最大高さを制限
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: notifications.length,
                    itemBuilder: (context, index) {
                      final notification = notifications[index];
                      return Card(
                        color: const Color(0xFF4A5568),
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            // 個別の通知詳細ダイアログを表示
                            _showNotificationDetailDialog(notification);
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.redAccent,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        '重要',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        notification.title,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.arrow_forward_ios,
                                      color: Colors.grey,
                                      size: 16,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  notification.content.length > 100
                                      ? '${notification.content.substring(0, 100)}...'
                                      : notification.content,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                ),
                                if (notification.content.length > 100)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 4),
                                    child: Text(
                                      'タップして全文を表示',
                                      style: TextStyle(
                                        color: Colors.orangeAccent,
                                        fontSize: 11,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '送信者: ${notification.adminUsername}',
                                      style: const TextStyle(
                                        color: Colors.grey,
                                        fontSize: 10,
                                      ),
                                    ),
                                    Text(
                                      _formatDateTime(notification.createdAt),
                                      style: const TextStyle(
                                        color: Colors.grey,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                // 全ての重要通知を既読にマーク
                _markImportantNotificationsAsRead(notifications);
              },
              style: TextButton.styleFrom(
                backgroundColor: Colors.grey.withOpacity(0.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                '確認しました',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // 個別の通知詳細を表示するダイアログ
  void _showNotificationDetailDialog(AppNotificationall notification) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2D3748),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.redAccent,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '重要',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  notification.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 送信者と日時の情報
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '送信者: ${notification.adminUsername}',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        _formatDateTime(notification.createdAt),
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // 全文表示
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxHeight: 400, // 最大高さを制限
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      notification.content,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              style: TextButton.styleFrom(
                backgroundColor: Colors.orangeAccent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                '閉じる',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // 重要通知を既読にマークする
  Future<void> _markImportantNotificationsAsRead(
    List<AppNotificationall> notifications,
  ) async {
    if (currentUser == null) return;

    try {
      for (final notification in notifications) {
        await NotificationServiceglobal.markAsRead(
          currentUser!.firebaseUid,
          notification.id,
          notification.targetType,
        );
      }

      // 既読後にSnackBarで確認メッセージ
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${notifications.length}件のお知らせを既読にしました'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      print('重要通知既読マークエラー: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('既読の更新に失敗しました'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // 日時フォーマット用のヘルパーメソッド
  String _formatDateTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return '${difference.inDays}日前';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}時間前';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}分前';
    } else {
      return 'たった今';
    }
  }
}

class NotificationItem {
  final String id;
  final String title;
  final String content;
  final DateTime date;
  bool isRead;

  NotificationItem({
    required this.id,
    required this.title,
    required this.content,
    required this.date,
    this.isRead = false,
  });

  // Firestoreからのデータ変換
  factory NotificationItem.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    return NotificationItem(
      id: doc.id,
      title: data['title'] ?? '',
      content: data['content'] ?? '',
      date: (data['date'] as Timestamp).toDate(),
      isRead: data['isRead'] ?? false,
    );
  }

  // Firestoreへのデータ変換
  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'content': content,
      'date': Timestamp.fromDate(date),
      'isRead': isRead,
    };
  }
}

// 5. NotificationScreen
class NotificationScreen extends StatefulWidget {
  final String userId;

  const NotificationScreen({Key? key, required this.userId}) : super(key: key);

  @override
  _NotificationScreenState createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  List<AppNotificationall> _notifications = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    setState(() {
      _isLoading = true;
    });

    final notifications = await NotificationServiceglobal.getUserNotifications(
      widget.userId,
    );

    setState(() {
      _notifications = notifications;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A202C),
      appBar: AppBar(
        title: const Text('お知らせ'),
        backgroundColor: const Color(0xFF2D3748),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadNotifications,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _notifications.isEmpty
          ? const Center(
              child: Text(
                'お知らせはありません',
                style: TextStyle(color: Colors.grey, fontSize: 16),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _notifications.length,
              itemBuilder: (context, index) {
                final notification = _notifications[index];
                return _buildNotificationCard(notification);
              },
            ),
    );
  }

  Widget _buildNotificationCard(AppNotificationall notification) {
    return Card(
      color: const Color(0xFF2D3748),
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (notification.isImportant)
              const Icon(Icons.priority_high, color: Colors.orange, size: 20),
            if (!notification.isRead)
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                notification.title,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: notification.isRead
                      ? FontWeight.normal
                      : FontWeight.bold,
                ),
              ),
            ),
            if (notification.targetType == 'all')
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '全体',
                  style: TextStyle(color: Colors.blue, fontSize: 10),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            Text(
              notification.content,
              style: const TextStyle(color: Colors.grey),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${notification.createdAt.year}/${notification.createdAt.month}/${notification.createdAt.day}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                Text(
                  '送信者: ${notification.adminUsername}',
                  style: const TextStyle(color: Colors.grey, fontSize: 10),
                ),
              ],
            ),
          ],
        ),
        onTap: () {
          _markAsReadAndShowDetail(notification);
        },
      ),
    );
  }

  void _markAsReadAndShowDetail(AppNotificationall notification) async {
    if (!notification.isRead) {
      await NotificationServiceglobal.markAsRead(
        widget.userId,
        notification.id,
        notification.targetType,
      );
      _loadNotifications(); // リロードして既読状態を反映
    }

    _showNotificationDetail(context, notification);
  }

  void _showNotificationDetail(
    BuildContext context,
    AppNotificationall notification,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: Row(
          children: [
            if (notification.isImportant)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Icon(Icons.priority_high, color: Colors.orange),
              ),
            Expanded(
              child: Text(
                notification.title,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                notification.content,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              Text(
                '送信者: ${notification.adminUsername}',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              Text(
                '送信日時: ${notification.createdAt.year}/${notification.createdAt.month}/${notification.createdAt.day} ${notification.createdAt.hour}:${notification.createdAt.minute.toString().padLeft(2, '0')}',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('閉じる'),
          ),
        ],
      ),
    );
  }
}

// お問い合わせフォーム画面
class ContactFormScreen extends StatefulWidget {
  const ContactFormScreen({Key? key}) : super(key: key);

  @override
  _ContactFormScreenState createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends State<ContactFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();
  User? currentUser;
  String _selectedCategory = 'バグ報告';

  final List<String> _categories = ['バグ報告', '機能要望', '使い方について', 'その他'];

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
  }

  Future<void> _loadCurrentUser() async {
    final firebaseUser = AuthService().currentUser;
    if (firebaseUser != null) {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(firebaseUser.uid)
          .get();

      if (userDoc.exists) {
        setState(() {
          currentUser = User(
            username: userDoc['username'],
            firebaseUid: firebaseUser.uid,
            userId: userDoc['user_id'],
            anonymousId: userDoc['anonymous_id'],
            email: userDoc['email'] ?? 'anonymous@example.com', // メールアドレスがない場合
            photoURL: userDoc['photo_url'] ?? 'photo',
            bio: userDoc['bio'] ?? '',
            subscription: userDoc['subscription'] ?? '',
            trialEndDate: userDoc['trial_end_date'] ?? '',
            createdAt: userDoc['created_at'] ?? '', // アカウント作成日
            updatedAt: userDoc['updated_at'] ?? '', // 最終更新日
          );
        });
      }
    }
  }

  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A202C),
      appBar: AppBar(
        title: const Text('お問い合わせ'),
        backgroundColor: const Color(0xFF2D3748),
        foregroundColor: Colors.white,
      ),
      body: Form(
        key: _formKey,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'カテゴリー',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _selectedCategory,
                dropdownColor: const Color(0xFF2D3748),
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF2D3748),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                items: _categories.map((category) {
                  return DropdownMenuItem(
                    value: category,
                    child: Text(category),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() {
                    _selectedCategory = value!;
                  });
                },
              ),
              const SizedBox(height: 20),
              const Text(
                '件名',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _subjectController,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF2D3748),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  hintText: '件名を入力してください',
                  hintStyle: const TextStyle(color: Colors.grey),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return '件名を入力してください';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              const Text(
                'お問い合わせ内容',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: TextFormField(
                  controller: _messageController,
                  style: const TextStyle(color: Colors.white),
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: const Color(0xFF2D3748),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    hintText:
                        'お問い合わせ内容を詳しく入力してください。\n個人で開発しているので対応に時間がかかるかもしれません。',
                    hintStyle: const TextStyle(color: Colors.grey),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'お問い合わせ内容を入力してください';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _submitForm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    '送信',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _submitForm() async {
    if (_formKey.currentState!.validate()) {
      try {
        // ローディング表示
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) =>
              const Center(child: CircularProgressIndicator()),
        );

        // Firestoreにデータを保存
        await FirebaseFirestore.instance.collection('contacts').add({
          'category': _selectedCategory,
          'subject': _subjectController.text,
          'message': _messageController.text,
          'timestamp': FieldValue.serverTimestamp(),
          'status': 'pending', // pending, processing, resolved
          'username': currentUser!.username,
          'firestore_uid': currentUser!.firebaseUid,
        });

        Navigator.pop(context); // ローディングを閉じる

        // 成功ダイアログ
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: const Color(0xFF2D3748),
            title: const Text('送信完了', style: TextStyle(color: Colors.white)),
            content: const Text(
              'お問い合わせを送信しました。\n回答までお待ちください。',
              style: TextStyle(color: Colors.grey),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(context);
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } catch (e) {
        Navigator.pop(context); // ローディングを閉じる

        // エラーダイアログ
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: const Color(0xFF2D3748),
            title: const Text('エラー', style: TextStyle(color: Colors.white)),
            content: Text(
              '送信に失敗しました。\nもう一度お試しください。',
              style: TextStyle(color: Colors.grey),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }
}

class Subscription {
  final String subscriptionId;
  final String userId;
  final SubscriptionPlan plan;
  final SubscriptionStatus status;
  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? canceledAt;
  final String? paymentMethodId;
  final double price;
  final String currency;
  final String? externalSubscriptionId; // Stripe、Apple、Googleなどの外部ID

  Subscription({
    required this.subscriptionId,
    required this.userId,
    required this.plan,
    required this.status,
    required this.startDate,
    this.endDate,
    this.canceledAt,
    this.paymentMethodId,
    required this.price,
    required this.currency,
    this.externalSubscriptionId,
  });

  factory Subscription.fromJson(Map<String, dynamic> json) {
    return Subscription(
      subscriptionId: json['subscription_id'] as String,
      userId: json['user_id'] as String,
      plan: SubscriptionPlan.values.firstWhere(
        (e) => e.toString().split('.').last == json['plan'],
        orElse: () => SubscriptionPlan.free,
      ),
      status: SubscriptionStatus.values.firstWhere(
        (e) => e.toString().split('.').last == json['status'],
        orElse: () => SubscriptionStatus.expired,
      ),
      startDate: _safeTimestampToDateTime(json['start_date']),
      endDate: _safeTimestampToDateTime(json['end_date']),
      canceledAt: json['canceled_at'] != null
          ? _safeTimestampToDateTime(json['canceled_at'])
          : null,
      paymentMethodId: json['payment_method_id'] as String?,
      price: (json['price'] as num).toDouble(),
      currency: json['currency'] as String? ?? 'JPY',
      externalSubscriptionId: json['external_subscription_id'] as String?,
    );
  }
  // 安全なTimestamp変換メソッド（nullableに対応）
  static DateTime? _safeTimestampToDateTime(dynamic timestamp) {
    if (timestamp == null) {
      print('[DEBUG] Timestampがnull');
      return null;
    }

    try {
      print(
        '[DEBUG] Timestamp変換: value=$timestamp, type=${timestamp.runtimeType}',
      );

      if (timestamp is Timestamp) {
        final result = timestamp.toDate();
        print('[DEBUG] Timestamp -> DateTime変換成功: $result');
        return result;
      } else if (timestamp is String) {
        final result = DateTime.parse(timestamp);
        print('[DEBUG] String -> DateTime変換成功: $result');
        return result;
      } else if (timestamp is int) {
        final result = DateTime.fromMillisecondsSinceEpoch(timestamp);
        print('[DEBUG] int -> DateTime変換成功: $result');
        return result;
      } else {
        print(
          '[WARN] 予期しないTimestamp型: ${timestamp.runtimeType}, value: $timestamp',
        );
        return DateTime.now();
      }
    } catch (e) {
      print(
        '[ERROR] Timestamp変換エラー: $e, value: $timestamp, type: ${timestamp.runtimeType}',
      );
      return DateTime.now();
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'subscription_id': subscriptionId,
      'user_id': userId,
      'plan': plan.toString().split('.').last,
      'status': status.toString().split('.').last,
      'start_date': Timestamp.fromDate(startDate!),
      'end_date': Timestamp.fromDate(endDate!),
      'price': price,
      'currency': currency,
      'external_subscription_id': externalSubscriptionId,
      'canceled_at': canceledAt != null
          ? Timestamp.fromDate(canceledAt!)
          : null,
    };
  }

  Subscription copyWith({
    String? subscriptionId,
    String? userId,
    SubscriptionPlan? plan,
    SubscriptionStatus? status,
    DateTime? startDate,
    DateTime? endDate,
    DateTime? canceledAt,
    String? paymentMethodId,
    double? price,
    String? currency,
    String? externalSubscriptionId,
  }) {
    return Subscription(
      subscriptionId: subscriptionId ?? this.subscriptionId,
      userId: userId ?? this.userId,
      plan: plan ?? this.plan,
      status: status ?? this.status,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      canceledAt: canceledAt ?? this.canceledAt,
      paymentMethodId: paymentMethodId ?? this.paymentMethodId,
      price: price ?? this.price,
      currency: currency ?? this.currency,
      externalSubscriptionId:
          externalSubscriptionId ?? this.externalSubscriptionId,
    );
  }
}

enum SubscriptionStatus { active, canceled, expired, pastDue, trialing }

enum SubscriptionPlan { free, premium, enterprise }

// Data Models
class User {
  final int? userId; //localなID
  final String firebaseUid; //FirebaseのID
  final String email;
  final String username;
  final String? photoURL;
  final String anonymousId;
  final String? bio;
  final Subscription? subscription;
  final DateTime? trialEndDate;
  final DateTime? birthday;
  final DateTime createdAt; // アカウント作成日
  final DateTime updatedAt; // 最終更新日
  final bool hasSeenTutorial; // 追加
  final int? termsVersion;
  final int? privacyVersion;
  final DateTime? termsAgreedAt;
  final bool deleted; // 追加: 論理削除フラグ
  bool? _cachedIsPremiumUser;
  DateTime? _cacheTimestamp;
  static const Duration _cacheValidDuration = Duration(
    minutes: 5,
  ); // キャッシュの有効期限

  User({
    required this.userId,
    required this.firebaseUid,
    required this.email,
    required this.username,
    this.photoURL,
    required this.anonymousId,
    this.bio = '',
    this.birthday,
    this.subscription,
    this.trialEndDate,
    this.hasSeenTutorial = false, // デフォルトはfalse
    this.termsVersion,
    this.privacyVersion,
    this.termsAgreedAt,
    this.deleted = false, // デフォルトは false

    DateTime? createdAt,
    DateTime? updatedAt,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  // 便利なゲッター
  bool get hasActiveSubscription {
    if (subscription == null) return false;

    final now = DateTime.now();
    return subscription!.status == SubscriptionStatus.active &&
        (subscription!.endDate == null || now.isBefore(subscription!.endDate!));
  }

  bool get isInTrial {
    return subscription == null &&
        trialEndDate != null &&
        trialEndDate!.isAfter(DateTime.now());
  }

  void _invalidateCache() {
    _cachedIsPremiumUser = null;
    _cacheTimestamp = null;
  }

  // 最適化されたisPremiumUserゲッター
  bool get isPremiumUser {
    // キャッシュが有効かチェック
    if (_cachedIsPremiumUser != null &&
        _cacheTimestamp != null &&
        DateTime.now().difference(_cacheTimestamp!) < _cacheValidDuration) {
      return _cachedIsPremiumUser!;
    }

    // キャッシュが無効または存在しない場合は再計算
    bool result = _calculateIsPremiumUser();

    // 結果をキャッシュ
    _cachedIsPremiumUser = result;
    _cacheTimestamp = DateTime.now();

    return result;
  }

  // 実際の計算ロジック（デバッグログを軽減）
  bool _calculateIsPremiumUser() {
    if (subscription == null) {
      return false;
    }

    bool statusActive = subscription!.status == SubscriptionStatus.active;
    bool notExpired =
        subscription!.endDate == null ||
        subscription!.endDate!.isAfter(DateTime.now());
    bool notCanceled = subscription!.canceledAt == null;

    return statusActive && notExpired && notCanceled;
  }

  SubscriptionPlan get currentPlan {
    if (hasActiveSubscription) {
      return subscription!.plan;
    } else if (isInTrial) {
      return SubscriptionPlan.premium; // 試用期間中はプレミアム扱い
    }
    return SubscriptionPlan.free;
  }

  bool get isSubscriptionExpiringSoon {
    if (subscription?.endDate == null) return false;

    final daysUntilExpiry = subscription!.endDate!
        .difference(DateTime.now())
        .inDays;
    return daysUntilExpiry <= 7 && daysUntilExpiry > 0;
  }

  factory User.fromFirebaseUser(
    firebase_auth.User firebaseUser, {
    int? userId,
    String? anonymousId,
    Subscription? subscription,
    DateTime? trialEndDate,
    bool? hasSeenTutorial,
    DateTime? createdAt,
    DateTime? updateAt,
  }) {
    return User(
      userId: userId,
      firebaseUid: firebaseUser.uid,
      email: firebaseUser.email ?? 'no-email@example.com',
      username: firebaseUser.displayName ?? '名無しユーザー',
      photoURL: firebaseUser.photoURL,
      anonymousId: anonymousId ?? '',
      bio: '',
      hasSeenTutorial: hasSeenTutorial ?? false,
      subscription: subscription,
      trialEndDate: trialEndDate,
      createdAt: createdAt, // アカウント作成日
      updatedAt: updateAt, // 最終更新日
    );
  }

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      userId: json['user_id'] as int,
      firebaseUid: json['firebase_uid'] as String? ?? 'unknown_uid',
      email: json['email'] as String? ?? 'no-email@example.com',
      username: json['username'] as String? ?? '名無しユーザー',
      photoURL: json['photo_url'] as String?,
      anonymousId: json['anonymous_id'] as String? ?? '',
      bio: json['bio'] as String?,
      subscription: json['subscription'] != null
          ? Subscription.fromJson(json['subscription'] as Map<String, dynamic>)
          : null,
      trialEndDate: _safeTimestampToDateTime(json['trial_end_date']),
      createdAt: _safeTimestampToDateTime(json['created_at']) ?? DateTime.now(),
      updatedAt: _safeTimestampToDateTime(json['updated_at']) ?? DateTime.now(),
      hasSeenTutorial: json['hasSeenTutorial'] ?? false,
      deleted: json['deleted'] ?? false, // 追加
    );
  }
  User copyWith({
    int? userId,
    String? firebaseUid,
    String? email,
    String? photoURL,
    String? anonymousId,
    String? username,
    String? bio,
    bool? hasSeenTutorial,
    Subscription? subscription,
    DateTime? trialEndDate,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? termsVersion,
    int? privacyVersion,
    DateTime? termsAgreedAt,
    String? subscribeStatus,
    bool? deleted, // 追加
  }) {
    return User(
      userId: userId ?? this.userId,
      firebaseUid: firebaseUid ?? this.firebaseUid,
      email: email ?? this.email,
      anonymousId: anonymousId ?? this.anonymousId,
      photoURL: photoURL ?? this.photoURL,
      username: username ?? this.username,
      bio: bio ?? this.bio,
      subscription: subscription ?? this.subscription,
      hasSeenTutorial: hasSeenTutorial ?? this.hasSeenTutorial,
      trialEndDate: trialEndDate ?? this.trialEndDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      termsVersion: termsVersion ?? this.termsVersion,
      privacyVersion: privacyVersion ?? this.privacyVersion,
      termsAgreedAt: termsAgreedAt ?? this.termsAgreedAt,
      deleted: deleted ?? this.deleted, // 追加
    );
  }

  static DateTime? _safeTimestampToDateTime(dynamic timestamp) {
    if (timestamp == null) {
      print('[DEBUG] Timestampがnull');
      return null;
    }

    try {
      print(
        '[DEBUG] Timestamp変換: value=$timestamp, type=${timestamp.runtimeType}',
      );

      if (timestamp is Timestamp) {
        final result = timestamp.toDate();
        print('[DEBUG] Timestamp -> DateTime変換成功: $result');
        return result;
      } else if (timestamp is String) {
        final result = DateTime.parse(timestamp);
        print('[DEBUG] String -> DateTime変換成功: $result');
        return result;
      } else if (timestamp is int) {
        final result = DateTime.fromMillisecondsSinceEpoch(timestamp);
        print('[DEBUG] int -> DateTime変換成功: $result');
        return result;
      } else {
        print(
          '[WARN] 予期しないTimestamp型: ${timestamp.runtimeType}, value: $timestamp',
        );
        return DateTime.now();
      }
    } catch (e) {
      print(
        '[ERROR] Timestamp変換エラー: $e, value: $timestamp, type: ${timestamp.runtimeType}',
      );
      return DateTime.now();
    }
  }
}

class SearchTab extends StatefulWidget {
  final User currentUser;
  final List<Post> posts;
  final List<Map<String, String>> categories;
  final String selectedCategory;
  final Function(String) onCategoryChanged;
  // 他の必要なコールバック関数...
  final Function(String, String) onVote;
  final Function(String) onLike;
  final Function(String) onShare;
  final Function(String, String) onAddComment;
  final Function(String, String) onDeleteComment; // 追加
  final Function(String, String) onLikeComment; // 追加
  final Map<String, List<Comment>> postComments; // 追加
  final Function(String) onDeletePost; // 追加
  final Function(String, String) onEditPost; // 追加
  final Function(Post, String) getVotePercentage;
  final Map<String, bool> showComments;
  final Map<String, String> commentTexts;
  final Map<String, bool> showEditForm;
  final Map<String, String> editingTexts;
  final Map<String, bool> revealStates;
  final Function(String) onUserTap;
  final Function(String) onToggleComments;
  final Function(String, String) onCommentTextChanged;
  final Function(String) onToggleEditForm;
  final Function(String, String) onEditTextChanged;
  final Function(String, String) onReportPost;
  final Function(String, String) onBlockUser;
  final Function(String, String, String) onReportComment; // 追加: コメント通報

  const SearchTab({
    Key? key,
    required this.currentUser,
    required this.posts,
    required this.categories,
    required this.selectedCategory,
    required this.onCategoryChanged,
    required this.onVote,
    required this.onLike,
    required this.onShare,
    required this.onDeleteComment,
    required this.onAddComment,
    required this.onLikeComment,
    required this.postComments,
    required this.onDeletePost,
    required this.onEditPost,
    required this.getVotePercentage,
    required this.showComments,
    required this.commentTexts,
    required this.showEditForm,
    required this.editingTexts,
    required this.revealStates,
    required this.onUserTap,
    required this.onReportComment,
    required this.onToggleComments,
    required this.onCommentTextChanged,
    required this.onToggleEditForm,
    required this.onEditTextChanged,
    required this.onReportPost,
    required this.onBlockUser,
  }) : super(key: key);

  @override
  _SearchTabState createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  List<Post> _searchResults = [];
  Map<String, bool> _localRevealStates = {};
  bool _isLoading = false;
  String _currentQuery = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SearchTab oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 親から新しいデータが来た時に検索結果も更新
    if (oldWidget.posts != widget.posts) {
      _updateSearchResultsWithLatestData();
    }
  }

  // 親のpostsデータで検索結果を更新するメソッド
  void _updateSearchResultsWithLatestData() {
    if (_searchResults.isNotEmpty) {
      setState(() {
        // 検索結果の各投稿を親のpostsデータで更新
        _searchResults = _searchResults.map((searchPost) {
          // 親のpostsから同じIDの投稿を探す
          final updatedPost = widget.posts.firstWhere(
            (p) => p.firebasePid == searchPost.firebasePid,
            orElse: () => searchPost, // 見つからない場合は元のデータを使用
          );
          return updatedPost;
        }).toList();
      });
    }
  }

  Future<void> _handleVote(String postId, String voteType) async {
    print('🗳️ SearchTab Vote handler - PostId: $postId');

    // 1. 先にローカル状態を更新
    setState(() {
      _localRevealStates[postId] = true;

      // 検索結果内の該当投稿も更新
      _searchResults = _searchResults.map((post) {
        if (post.firebasePid == postId) {
          return Post(
            firebasePid: post.firebasePid,
            content: post.content,
            explanation: post.explanation,
            truthComment: post.truthComment,
            lieComment: post.lieComment,
            actualTruth: post.actualTruth,
            timestamp: post.timestamp,
            username: post.username,
            firebaseUid: post.firebaseUid,
            category: post.category,
            truthVotes: post.truthVotes,
            lieVotes: post.lieVotes,
            comments: post.comments,
            likes: post.likes,
            shares: post.shares,
            userVote: voteType, // 投票状態を更新
            userLiked: post.userLiked,
            revealed: true, // reveal状態を更新
            photoURL: post.photoURL,
            deleted: post.deleted,
            isPremium: post.isPremium,
            anonymousId: post.anonymousId,
          );
        }
        return post;
      }).toList();
    });

    // 2. 親のコールバックを呼び出し
    await widget.onVote(postId, voteType);

    // 3. バックグラウンドで最新データを取得
    await _updateSearchResultWithVote(postId, voteType);
  }

  // 🔽 投票後の検索結果更新
  Future<void> _updateSearchResultWithVote(
    String postId,
    String voteType,
  ) async {
    try {
      // Firestoreから最新データを取得
      final postDoc = await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .get();

      if (!postDoc.exists) return;

      // ユーザーの投票状態とreveal状態を取得
      final userVote = await FirebaseVoteService.getUserVoteForPost(
        widget.currentUser.firebaseUid,
        postId,
      );

      final isRevealed = await FirebaseRevealService.isRevealedByUser(
        postId,
        widget.currentUser.firebaseUid,
      );

      setState(() {
        _localRevealStates[postId] = isRevealed;

        // 検索結果を更新
        _searchResults = _searchResults.map((post) {
          if (post.firebasePid == postId) {
            final updatedPost = Post.fromFirestore(postDoc);
            return Post(
              firebasePid: updatedPost.firebasePid,
              content: updatedPost.content,
              explanation: updatedPost.explanation,
              truthComment: updatedPost.truthComment,
              lieComment: updatedPost.lieComment,
              actualTruth: updatedPost.actualTruth,
              timestamp: updatedPost.timestamp,
              username: updatedPost.username,
              firebaseUid: updatedPost.firebaseUid,
              category: updatedPost.category,
              truthVotes: updatedPost.truthVotes,
              lieVotes: updatedPost.lieVotes,
              comments: updatedPost.comments,
              likes: updatedPost.likes,
              shares: updatedPost.shares,
              userVote: userVote,
              userLiked: updatedPost.userLiked,
              revealed: isRevealed, // 正しいreveal状態を設定
              photoURL: updatedPost.photoURL,
              deleted: updatedPost.deleted,
              isPremium: updatedPost.isPremium,
              anonymousId: updatedPost.anonymousId,
            );
          }
          return post;
        }).toList();
      });
    } catch (e) {
      print('検索結果更新エラー: $e');
    }
  }

  // 表示する投稿リストを取得（検索結果のみ表示）
  List<Post> get _displayPosts {
    if (_currentQuery.isEmpty) {
      // 検索していない場合は何も表示しない
      return [];
    } else {
      // 検索している場合は検索結果を表示
      return _searchResults;
    }
  }

  // Firestoreから直接検索する関数
  Future<void> _performSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _currentQuery = '';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _currentQuery = query;
    });

    try {
      List<Post> results = [];

      // 1. 投稿内容での検索（部分一致）
      results.addAll(await _searchByContent(query));

      // 2. ユーザー名での検索
      results.addAll(await _searchByUsername(query));

      // 3. カテゴリでの検索
      results.addAll(await _searchByCategory(query));

      // 4. anonymousIdでの検索
      results.addAll(await _searchByAnonymousId(query));

      // 重複を除去してタイムスタンプでソート
      final uniqueResults = <String, Post>{};
      for (final post in results) {
        uniqueResults[post.firebasePid] = post;
      }

      final sortedResults = uniqueResults.values.toList()
        ..sort(
          (a, b) => (b.timestamp ?? Timestamp.now()).compareTo(
            a.timestamp ?? Timestamp.now(),
          ),
        );

      // 🔽 ユーザーの状態（投票、いいね、reveal）を取得して更新
      final postsWithUserStates = await _addUserStatesToPosts(sortedResults);

      setState(() {
        _searchResults = postsWithUserStates;
        _isLoading = false;
      });
    } catch (e) {
      print('検索エラー: $e');
      setState(() {
        _searchResults = [];
        _isLoading = false;
      });
    }
  }

  // 🔽 新規追加: 投稿リストにユーザーの状態を追加
  Future<List<Post>> _addUserStatesToPosts(List<Post> posts) async {
    if (posts.isEmpty) return posts;

    try {
      final currentUserId = widget.currentUser.firebaseUid;

      // 並列でユーザーの状態を取得
      final postIds = posts.map((post) => post.firebasePid).toList();

      final userVotesFuture = FirebaseVoteService.getUserVotes(currentUserId);
      final userRevealsFuture = FirebaseRevealService.getUserRevealStates(
        postIds,
        currentUserId,
      );
      final userLikesFuture = FirebaseLikeService.getUserLikes(
        currentUserId,
        posts,
      );

      final results = await Future.wait([
        userVotesFuture,
        userRevealsFuture,
        userLikesFuture,
      ]);

      final userVotes = results[0] as Map<String, String>;
      final userReveals = results[1] as Map<String, bool>;
      final userLikes = results[2] as Map<String, bool>;

      // 投稿にユーザーの状態を設定
      return posts.map((post) {
        return Post(
          firebasePid: post.firebasePid,
          content: post.content,
          explanation: post.explanation,
          truthComment: post.truthComment,
          lieComment: post.lieComment,
          actualTruth: post.actualTruth,
          timestamp: post.timestamp,
          username: post.username,
          firebaseUid: post.firebaseUid,
          category: post.category,
          truthVotes: post.truthVotes,
          lieVotes: post.lieVotes,
          comments: post.comments,
          likes: post.likes,
          shares: post.shares,
          userVote: userVotes[post.firebasePid], // ユーザーの投票状態
          userLiked: userLikes[post.firebasePid] ?? false, // ユーザーのいいね状態
          revealed: userReveals[post.firebasePid] ?? false, // ユーザーのreveal状態
          photoURL: post.photoURL,
          deleted: post.deleted,
          isPremium: post.isPremium,
          anonymousId: post.anonymousId,
        );
      }).toList();
    } catch (e) {
      print('ユーザー状態取得エラー: $e');
      return posts; // エラーの場合は元のデータを返す
    }
  }

  // 🔽 新規追加: anonymousidでの検索（完全一致）
  Future<List<Post>> _searchByAnonymousId(String query) async {
    try {
      final results = <Post>[];

      // anonymousidは完全一致で検索
      final snapshot = await FirebaseFirestore.instance
          .collection('posts')
          .where('anonymousid', isEqualTo: query)
          .orderBy('timestamp', descending: true)
          .limit(100)
          .get();

      for (final doc in snapshot.docs) {
        results.add(Post.fromFirestore(doc));
      }

      return results;
    } catch (e) {
      print('anonymousid検索エラー: $e');
      return [];
    }
  }

  // 投稿内容での検索
  Future<List<Post>> _searchByContent(String query) async {
    try {
      final List<Post> results = [];

      final snapshot = await FirebaseFirestore.instance
          .collection('posts')
          .orderBy('timestamp', descending: true)
          .limit(500)
          .get();

      for (final doc in snapshot.docs) {
        final post = Post.fromFirestore(doc);
        if (post.content.toLowerCase().contains(query.toLowerCase())) {
          results.add(post);
        }
      }

      return results;
    } catch (e) {
      print('内容検索エラー: $e');
      return [];
    }
  }

  // ユーザー名での検索
  Future<List<Post>> _searchByUsername(String query) async {
    try {
      final results = <Post>[];

      final snapshot = await FirebaseFirestore.instance
          .collection('posts')
          .where('username', isGreaterThanOrEqualTo: query)
          .where('username', isLessThan: query + '\uf8ff')
          .orderBy('username')
          .orderBy('timestamp', descending: true)
          .limit(100)
          .get();

      for (final doc in snapshot.docs) {
        results.add(Post.fromFirestore(doc));
      }

      return results;
    } catch (e) {
      print('ユーザー名検索エラー: $e');
      return [];
    }
  }

  // カテゴリでの検索
  Future<List<Post>> _searchByCategory(String query) async {
    try {
      final results = <Post>[];

      final categoryMap = {
        '日常': 'daily',
        'うんちく': 'trivia',
        '科学': 'science',
        'エンタメ': 'entertainment',
        'その他': 'other',
      };

      String? categoryValue = categoryMap[query];
      if (categoryValue == null) {
        categoryValue = categoryMap.values.contains(query.toLowerCase())
            ? query.toLowerCase()
            : null;
      }

      if (categoryValue != null) {
        final snapshot = await FirebaseFirestore.instance
            .collection('posts')
            .where('category', isEqualTo: categoryValue)
            .orderBy('timestamp', descending: true)
            .limit(100)
            .get();

        for (final doc in snapshot.docs) {
          results.add(Post.fromFirestore(doc));
        }
      }

      return results;
    } catch (e) {
      print('カテゴリ検索エラー: $e');
      return [];
    }
  }

  // 日付フィルタリング（検索結果に対して適用）
  List<Post> _filterByDate(List<Post> posts, DateRange range) {
    DateTime now = DateTime.now();
    DateTime startDate;

    switch (range) {
      case DateRange.today:
        startDate = DateTime(now.year, now.month, now.day);
        break;
      case DateRange.week:
        startDate = now.subtract(Duration(days: 7));
        break;
      case DateRange.month:
        startDate = now.subtract(Duration(days: 30));
        break;
      case DateRange.all:
        return posts;
    }

    return posts.where((post) {
      if (post.timestamp == null) return false;
      DateTime postDate = post.timestamp!.toDate();
      return postDate.isAfter(startDate);
    }).toList();
  }

  // 検索結果をリフレッシュ
  Future<void> _refreshSearch() async {
    if (_currentQuery.isNotEmpty) {
      await _performSearch(_currentQuery);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          // カテゴリフィルター（タイムライン表示時のみ）
          if (_currentQuery.isEmpty) _buildCategoryFilter(),

          // 検索バーセクション
          _buildSearchSection(),

          // タブバー
          TabBar(
            controller: _tabController,
            tabs: const [
              Tab(text: '全て'),
              Tab(text: '今日'),
              Tab(text: '今週'),
              Tab(text: '今月'),
            ],
            indicatorColor: Colors.indigoAccent,
            labelColor: Colors.indigoAccent,
            unselectedLabelColor: Colors.grey,
          ),

          // 検索結果/タイムライン表示
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildPostsList(_displayPosts),
                _buildPostsList(_filterByDate(_displayPosts, DateRange.today)),
                _buildPostsList(_filterByDate(_displayPosts, DateRange.week)),
                _buildPostsList(_filterByDate(_displayPosts, DateRange.month)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // カテゴリフィルター（タイムラインと同じ）
  Widget _buildCategoryFilter() {
    return Container(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: widget.categories.map((category) {
            final isSelected = widget.selectedCategory == category['value'];
            return GestureDetector(
              onTap: () => widget.onCategoryChanged(category['value']!),
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? const LinearGradient(
                          colors: [Colors.indigoAccent, Colors.purpleAccent],
                        )
                      : null,
                  color: isSelected ? null : const Color(0xFF2D3748),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  category['label']!,
                  style: TextStyle(
                    color: isSelected ? Colors.white : Colors.grey,
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildSearchSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: '投稿内容、ユーザー名、カテゴリなどで検索...',
          hintStyle: TextStyle(color: Colors.grey[400]),
          prefixIcon: const Icon(Icons.search, color: Colors.grey),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, color: Colors.grey),
                  onPressed: () {
                    _searchController.clear();
                    _performSearch('');
                  },
                )
              : null,
          filled: true,
          fillColor: const Color(0xFF2D3748),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
        style: const TextStyle(color: Colors.white),
        onChanged: (value) {
          setState(() {});
          // デバウンス効果付きリアルタイム検索
          Future.delayed(const Duration(milliseconds: 500), () {
            if (value == _searchController.text) {
              _performSearch(value);
            }
          });
        },
        onSubmitted: _performSearch,
      ),
    );
  }

  Widget _buildPostsList(List<Post> posts) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (posts.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _currentQuery.isEmpty ? Icons.search : Icons.search_off,
              color: Colors.grey,
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              _currentQuery.isEmpty
                  ? '検索キーワードを入力してください'
                  : '「$_currentQuery」の検索結果が見つかりません',
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refreshSearch,
      child: Column(
        children: [
          // 検索結果数の表示（検索時のみ）
          if (_currentQuery.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.search, size: 16, color: Colors.grey[400]),
                  const SizedBox(width: 8),
                  Text(
                    '「$_currentQuery」の検索結果: ${posts.length}件',
                    style: TextStyle(color: Colors.grey[400], fontSize: 14),
                  ),
                ],
              ),
            ),

          // 投稿リスト
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: posts.length,
              itemBuilder: (context, index) {
                final post = posts[index];
                return Column(
                  children: [
                    // 検索時のハイライト表示（PostCardの上に表示）
                    if (_currentQuery.isNotEmpty &&
                        (post.content.toLowerCase().contains(
                              _currentQuery.toLowerCase(),
                            ) ||
                            post.username.toLowerCase().contains(
                              _currentQuery.toLowerCase(),
                            ) ||
                            // 🔽 anonymousidのマッチも追加
                            (post.anonymousId?.toLowerCase() ?? '').contains(
                              _currentQuery.toLowerCase(),
                            )))
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.yellow.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.yellow.withOpacity(0.5),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.search,
                                  size: 16,
                                  color: Colors.orange,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'マッチした内容:',
                                  style: TextStyle(
                                    color: Colors.orange,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            if ((post.anonymousId?.toLowerCase() ?? '')
                                .contains(_currentQuery.toLowerCase()))
                              RichText(
                                text: TextSpan(
                                  children: [
                                    TextSpan(
                                      text: 'AnonymousID: ',
                                      style: TextStyle(
                                        color: Colors.grey[400],
                                        fontSize: 12,
                                      ),
                                    ),
                                    _highlightSearchText(
                                      post.anonymousId ?? '',
                                      _currentQuery,
                                    ),
                                  ],
                                ),
                              )
                            else
                              RichText(
                                text: _highlightSearchText(
                                  post.content,
                                  _currentQuery,
                                ),
                              ),
                          ],
                        ),
                      ),

                    // 修正されたPostCard - コールバックをラップ
                    PostCard(
                      post: post,
                      currentUserFirebaseUid: widget.currentUser.firebaseUid,

                      // 🔽 onVoteをラップして後処理を追加
                      onVote: _handleVote,
                      // 🔽 onLikeをラップして後処理を追加
                      onLike: (postId) async {
                        await widget.onLike(postId);
                        _updateSearchResultsWithLatestData();
                      },

                      onShare: widget.onShare,
                      onAddComment: widget.onAddComment,
                      onLikeComment: widget.onLikeComment,
                      onDeleteComment: widget.onDeleteComment,
                      postComments: widget.postComments,
                      onDeletePost: widget.onDeletePost,
                      onEditPost: widget.onEditPost,
                      getVotePercentage: widget.getVotePercentage,
                      showComments: widget.showComments,
                      commentTexts: widget.commentTexts,
                      showEditForm: widget.showEditForm,
                      editingTexts: widget.editingTexts,
                      revealStates: widget.revealStates,
                      onUserTap: widget.onUserTap,
                      onToggleComments: widget.onToggleComments,
                      onCommentTextChanged: widget.onCommentTextChanged,
                      onToggleEditForm: widget.onToggleEditForm,
                      onEditTextChanged: widget.onEditTextChanged,
                      onReportPost: widget.onReportPost,
                      onBlockUser: widget.onBlockUser,
                      onReportComment: widget.onReportComment,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // 検索キーワードのハイライト表示
  TextSpan _highlightSearchText(String text, String query) {
    if (query.isEmpty) {
      return TextSpan(text: text, style: const TextStyle(fontSize: 16));
    }

    List<TextSpan> spans = [];
    String lowerText = text.toLowerCase();
    String lowerQuery = query.toLowerCase();

    int start = 0;
    int index = lowerText.indexOf(lowerQuery);

    while (index != -1) {
      if (index > start) {
        spans.add(
          TextSpan(
            text: text.substring(start, index),
            style: const TextStyle(fontSize: 16),
          ),
        );
      }

      spans.add(
        TextSpan(
          text: text.substring(index, index + query.length),
          style: const TextStyle(
            backgroundColor: Colors.yellow,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      );

      start = index + query.length;
      index = lowerText.indexOf(lowerQuery, start);
    }

    if (start < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(start),
          style: const TextStyle(fontSize: 16),
        ),
      );
    }

    return TextSpan(children: spans);
  }
}

// 日付範囲の列挙型
enum DateRange { today, week, month, all }

// 末尾に追加（新規）
class RankingPage extends StatelessWidget {
  const RankingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: '全体'),
              Tab(text: '日常'),
              Tab(text: 'うんちく'),
              Tab(text: '科学'),
              Tab(text: 'その他'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                RankingList(category: 'all'),
                RankingList(category: '日常'),
                RankingList(category: 'うんちく'),
                RankingList(category: '科学'),
                RankingList(category: 'その他'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ランキングリストウィジェットの修正
class RankingList extends StatelessWidget {
  final String category;
  const RankingList({required this.category, super.key});

  @override
  Widget build(BuildContext context) {
    final currentUser = firebase_auth.FirebaseAuth.instance.currentUser;
    final currentUserUid = currentUser?.uid;
    return FutureBuilder<List<Post>>(
      future: FirebaseVoteService.fetchRankedPosts(
        category,
        currentUserUid: currentUserUid, // ユーザーIDを渡す
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        } else if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text('エラー: ${snapshot.error}'),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    // 再読み込み
                    (context as Element).markNeedsBuild();
                  },
                  child: const Text('再読み込み'),
                ),
              ],
            ),
          );
        } else if (snapshot.hasData) {
          final posts = snapshot.data!;

          if (posts.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inbox_outlined, size: 48, color: Colors.grey),
                  SizedBox(height: 16),
                  Text('まだランキングに表示される投稿がありません'),
                ],
              ),
            );
          }

          return ListView.builder(
            itemCount: posts.length,
            itemBuilder: (context, index) {
              final post = posts[index];
              final totalVotes = post.truthVotes + post.lieVotes;
              final rank = index + 1;

              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: _getRankColor(rank),
                    child: Text(
                      '$rank',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(
                    post.content,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('投稿者: ${post.username}'),
                      Row(
                        children: [
                          Icon(
                            Icons.how_to_vote,
                            size: 16,
                            color: Colors.grey[600],
                          ),
                          const SizedBox(width: 4),
                          Text('総投票数: $totalVotes'),
                          const SizedBox(width: 16),
                          Icon(
                            Icons.category,
                            size: 16,
                            color: Colors.grey[600],
                          ),
                          const SizedBox(width: 4),
                          Text('${post.category ?? 'その他'}'),
                          // ユーザーの投票状態を表示
                          if (post.userVote != null) ...[
                            const SizedBox(width: 16),
                            Icon(
                              post.userVote == 'truth'
                                  ? Icons.check_circle
                                  : Icons.cancel,
                              size: 16,
                              color: post.userVote == 'truth'
                                  ? Colors.green
                                  : Colors.red,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              post.userVote == 'truth' ? '真実に投票済み' : '嘘に投票済み',
                              style: TextStyle(
                                fontSize: 12,
                                color: post.userVote == 'truth'
                                    ? Colors.green
                                    : Colors.red,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '真実: ${post.truthVotes}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.green,
                        ),
                      ),
                      Text(
                        '嘘: ${post.lieVotes}',
                        style: const TextStyle(fontSize: 12, color: Colors.red),
                      ),
                    ],
                  ),
                  onTap: () {
                    // 投稿詳細画面に遷移
                    // Navigator.push(context, MaterialPageRoute(builder: (context) => PostDetailPage(post: post)));
                  },
                ),
              );
            },
          );
        } else {
          return const Center(child: Text('データがありません'));
        }
      },
    );
  }

  Color _getRankColor(int rank) {
    switch (rank) {
      case 1:
        return Colors.amber; // 金色
      case 2:
        return Colors.grey; // 銀色
      case 3:
        return Colors.brown; // 銅色
      default:
        return Colors.blue; // その他
    }
  }
}

// 投稿取得

// 修正版：Firebaseでランキング取得

class ImageCropperWidget extends StatefulWidget {
  final Uint8List imageData;
  final Function(Uint8List) onCropped;

  const ImageCropperWidget({
    Key? key,
    required this.imageData,
    required this.onCropped,
  }) : super(key: key);

  @override
  State<ImageCropperWidget> createState() => _ImageCropperWidgetState();
}

class _ImageCropperWidgetState extends State<ImageCropperWidget> {
  final CropController _cropController = CropController();
  bool _isProcessing = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('プロフィール画像を調整'),
        backgroundColor: Colors.blue,
        actions: [
          IconButton(
            icon: const Icon(Icons.check),
            onPressed: _isProcessing ? null : _cropAndUploadImage,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Crop(
              image: widget.imageData,
              controller: _cropController,
              aspectRatio: 1.0, // 正方形
              withCircleUi: true, // 円形のUI
              baseColor: Colors.blue.shade900,
              maskColor: Colors.white.withAlpha(100),
              radius: 20,
              onCropped: (croppedData) {
                widget.onCropped(croppedData);
                Navigator.of(context).pop();
              },
            ),
          ),
          if (_isProcessing)
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: CircularProgressIndicator(),
            ),
        ],
      ),
    );
  }

  void _cropAndUploadImage() {
    if (_isProcessing) return;

    setState(() {
      _isProcessing = true;
    });

    _cropController.crop();
  }
}

// プロフィールタブの実装（先ほどのコードを少し修正）
class ProfileTab extends StatefulWidget {
  final User currentUser;
  final Function(String, String) onVote;
  final Function(String) onLike;
  final Function(String) onShare;
  final Function(String, String) onAddComment;
  final Function(String, String) onDeleteComment; // 追加
  final Function(String, String) onLikeComment; // 追加
  final Map<String, List<Comment>> postComments; // 追加
  final Function(String) onDeletePost;
  final Function(String, String) onEditPost;
  final Function(Post, String) getVotePercentage;
  final Map<String, bool> showComments;
  final Map<String, String> commentTexts;
  final Map<String, bool> showEditForm;
  final Map<String, String> editingTexts;
  final Map<String, bool> revealStates;
  final Function(String) onUserTap;
  final Function(String) onToggleComments;
  final Function(String, String) onCommentTextChanged;
  final Function(String) onToggleEditForm;
  final Function(String, String) onEditTextChanged;
  final Function(String, String) onReportPost;
  final Function(String, String) onBlockUser;
  final Function(String, String, String) onReportComment;

  const ProfileTab({
    Key? key,
    required this.currentUser,
    required this.onVote,
    required this.onLike,
    required this.onShare,
    required this.onDeleteComment,
    required this.onAddComment,
    required this.onLikeComment,
    required this.postComments,
    required this.onDeletePost,
    required this.onEditPost,
    required this.getVotePercentage,
    required this.showComments,
    required this.commentTexts,
    required this.showEditForm,
    required this.editingTexts,
    required this.revealStates,
    required this.onUserTap,
    required this.onToggleComments,
    required this.onCommentTextChanged,
    required this.onToggleEditForm,
    required this.onEditTextChanged,
    required this.onReportPost,
    required this.onBlockUser,
    required this.onReportComment,
  }) : super(key: key);

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<Post> userPosts = [];
  bool isLoading = true;
  bool isEditing = false;

  final TextEditingController _bioController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _anonymousidController =
      TextEditingController(); // 追加

  String currentUsername = '';
  String currentBio = '';
  String currentAnonymousid = ''; // 追加
  bool isCheckingAnonymousid = false; // 重複チェック状態

  // 追加：ユーザー情報のリアルタイム監視用
  StreamSubscription<DocumentSnapshot>? _userSubscription;

  @override
  void initState() {
    super.initState();
    _loadUserProfile(); // 追加：明示的にユーザー情報を取得
    _loadUserPosts();
    _setupUserListener(); // 追加：リアルタイム監視を設定
  }

  @override
  void dispose() {
    _userSubscription?.cancel(); // 追加：リスナーのクリーンアップ
    _bioController.dispose();
    _usernameController.dispose();
    _anonymousidController.dispose(); // 追加
    super.dispose();
  }

  // 追加：ユーザー情報をFirestoreから直接取得
  Future<void> _loadUserProfile() async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.currentUser.firebaseUid)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data()!;
        setState(() {
          currentUsername = data['username'] ?? widget.currentUser.username;
          currentBio = data['bio'] ?? widget.currentUser.bio ?? '';
          currentAnonymousid =
              data['anonymous_id'] ?? widget.currentUser.anonymousId ?? '';
          _usernameController.text = currentUsername;
          _bioController.text = currentBio;
          _anonymousidController.text = currentAnonymousid; // 追加
          if (currentAnonymousid.isEmpty) {
            currentAnonymousid = _generateDefaultAnonymousId();
          }
        });
      } else {
        // ドキュメントが存在しない場合はwidgetの値を使用
        setState(() {
          currentUsername = widget.currentUser.username;
          currentBio = widget.currentUser.bio ?? '';
          currentAnonymousid = widget.currentUser.anonymousId; // 追加
          if (currentAnonymousid.isEmpty) {
            currentAnonymousid = _generateDefaultAnonymousId();
          }
          _usernameController.text = currentUsername;
          _bioController.text = currentBio;
          _anonymousidController.text = currentAnonymousid; // 追加
        });
      }
    } catch (e) {
      print('ユーザー情報の取得に失敗しました: $e');
      // エラーの場合はwidgetの値を使用
      setState(() {
        currentUsername = widget.currentUser.username;
        currentBio = widget.currentUser.bio ?? '';
        currentAnonymousid = widget.currentUser.anonymousId;
        if (currentAnonymousid.isEmpty) {
          currentAnonymousid = _generateDefaultAnonymousId();
        } // 追加
        _usernameController.text = currentUsername;
        _bioController.text = currentBio;
        _anonymousidController.text = currentAnonymousid; // 追加
      });
    }
  }

  // 追加：ユーザー情報のリアルタイム監視
  void _setupUserListener() {
    _userSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.currentUser.firebaseUid)
        .snapshots()
        .listen((snapshot) {
          if (snapshot.exists && mounted) {
            final data = snapshot.data()!;
            final newUsername = data['username'] ?? '';
            final newBio = data['bio'] ?? '';
            final newAnonymousid = data['anonymous_id'] ?? ''; // 追加

            // 編集中でない場合のみ更新
            if (!isEditing) {
              setState(() {
                currentUsername = newUsername;
                currentBio = newBio;
                currentAnonymousid = newAnonymousid; // 追加
                _usernameController.text = newUsername;
                _bioController.text = newBio;
                _anonymousidController.text = newAnonymousid; // 追加
              });
            }
          }
        });
  }

  // 追加：Anonymous ID重複チェック関数
  Future<bool> _checkAnonymousidExists(String anonymousid) async {
    if (anonymousid.isEmpty) return false;

    try {
      final querySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('anonymous_id', isEqualTo: anonymousid)
          .limit(1)
          .get();

      // 自分以外のユーザーが同じanonymousidを使っている場合はtrue
      if (querySnapshot.docs.isNotEmpty) {
        final existingUser = querySnapshot.docs.first;
        return existingUser.id != widget.currentUser.firebaseUid;
      }

      return false;
    } catch (e) {
      print('Anonymous ID重複チェックエラー: $e');
      return false;
    }
  }

  // 追加：Anonymous ID入力時のリアルタイム重複チェック
  void _onAnonymousidChanged(String value) async {
    if (value.isEmpty || value == currentAnonymousid) {
      setState(() {
        isCheckingAnonymousid = false;
      });
      return;
    }

    setState(() {
      isCheckingAnonymousid = true;
    });

    // デバウンス処理（500ms待機）
    await Future.delayed(const Duration(milliseconds: 500));

    if (_anonymousidController.text == value && mounted) {
      final exists = await _checkAnonymousidExists(value);

      if (mounted) {
        setState(() {
          isCheckingAnonymousid = false;
        });

        if (exists) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('このAnonymous IDは既に使用されています'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _loadUserPosts() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('posts')
          .where('firebase_uid', isEqualTo: widget.currentUser.firebaseUid)
          .orderBy('timestamp', descending: true)
          .get();

      if (mounted) {
        setState(() {
          userPosts = snapshot.docs
              .map((doc) => Post.fromFirestore(doc))
              .toList();
          isLoading = false;
        });
      }
    } catch (e) {
      print('投稿の取得に失敗しました: $e');
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // ★追加：デフォルトのAnonymous ID生成関数
  String _generateDefaultAnonymousId() {
    // ユーザー名の最初の3文字 + ランダムな4桁の数字
    String baseId = currentUsername.isNotEmpty
        ? currentUsername.substring(
            0,
            currentUsername.length > 3 ? 3 : currentUsername.length,
          )
        : 'user';
    String randomNumbers =
        (1000 + (DateTime.now().millisecondsSinceEpoch % 9000)).toString();
    return '${baseId}_$randomNumbers';
  }

  Future<void> _updateProfile() async {
    try {
      final newBio = _bioController.text.trim();
      final newUsername = _usernameController.text.trim();
      final newAnonymousid = _anonymousidController.text.trim(); // 追加

      if (newUsername.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('ユーザーネームを入力してください')));
        return;
      }

      // Anonymous ID重複チェック
      if (newAnonymousid.isNotEmpty && newAnonymousid != currentAnonymousid) {
        final exists = await _checkAnonymousidExists(newAnonymousid);
        if (exists) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('このAnonymous IDは既に使用されています'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }
      }

      // 変更がない場合は早期リターン
      if (newUsername == currentUsername &&
          newBio == currentBio &&
          newAnonymousid == currentAnonymousid) {
        // 修正
        setState(() {
          isEditing = false;
        });
        return;
      }

      // ローディング状態を表示
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          backgroundColor: Color(0xFF2D3748),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('プロフィールを更新中...', style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
      );

      // バッチ処理を開始
      final batch = FirebaseFirestore.instance.batch();

      // 1. ユーザー情報を更新
      final userDocRef = FirebaseFirestore.instance
          .collection('users')
          .doc(widget.currentUser.firebaseUid);

      await userDocRef.set({
        'bio': newBio,
        'username': newUsername,
        'anonymousid': newAnonymousid, // 統一されたフィールド名を使用
        'updated_at': FieldValue.serverTimestamp(),
        // 既存のデータを保持するためのマージ
      }, SetOptions(merge: true));

      print('ユーザー情報の更新完了');
      // 2. ユーザー名が変更された場合のみ投稿を更新
      if (newUsername != currentUsername) {
        final postsQuery = await FirebaseFirestore.instance
            .collection('posts')
            .where('firebase_uid', isEqualTo: widget.currentUser.firebaseUid)
            .get();

        for (final postDoc in postsQuery.docs) {
          batch.update(postDoc.reference, {'username': newUsername});
        }
      }

      // 3. Anonymous IDが変更された場合の投稿更新（必要に応じて）
      if (newAnonymousid != currentAnonymousid) {
        final postsQuery = await FirebaseFirestore.instance
            .collection('posts')
            .where('firebase_uid', isEqualTo: widget.currentUser.firebaseUid)
            .get();

        for (final postDoc in postsQuery.docs) {
          batch.update(postDoc.reference, {'anonymous_id': newAnonymousid});
        }
      }

      // バッチをコミット
      await batch.commit();

      // ローディングダイアログを閉じる
      if (Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      // 状態を更新（リアルタイムリスナーが自動で更新するが、即座に反映させる）
      setState(() {
        isEditing = false;
        currentUsername = newUsername;
        currentBio = newBio;
        currentAnonymousid = newAnonymousid; // 追加
      });

      // 投稿リストを再読み込み
      await _loadUserPosts();

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('プロフィールを更新しました')));
      }
    } catch (e) {
      // エラー時はローディングダイアログを閉じる
      if (Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('更新に失敗しました: $e')));
      }
    }
  }

  // RefreshIndicatorのcallback関数も修正
  Future<void> _refreshData() async {
    await Future.wait([_loadUserProfile(), _loadUserPosts()]);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return RefreshIndicator(
      onRefresh: _refreshData, // 修正：両方のデータを更新
      child: ListView(
        children: [
          _buildHeader(),
          _buildStats(),
          const SizedBox(height: 16),
          if (isLoading)
            const Center(child: CircularProgressIndicator())
          else if (userPosts.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Text('投稿がありません'),
              ),
            )
          else
            ...userPosts.map(
              (post) => PostCard(
                post: post,
                currentUserFirebaseUid: widget.currentUser.firebaseUid,
                onVote: widget.onVote,
                onLike: widget.onLike,
                onShare: widget.onShare,
                onAddComment: widget.onAddComment,
                onDeletePost: widget.onDeletePost,
                onEditPost: widget.onEditPost,
                getVotePercentage: widget.getVotePercentage,
                showComments: widget.showComments,
                commentTexts: widget.commentTexts,
                showEditForm: widget.showEditForm,
                editingTexts: widget.editingTexts,
                revealStates: widget.revealStates,
                onUserTap: widget.onUserTap,
                onToggleComments: widget.onToggleComments,
                onCommentTextChanged: widget.onCommentTextChanged,
                onToggleEditForm: widget.onToggleEditForm,
                onEditTextChanged: widget.onEditTextChanged,
                onReportPost: widget.onReportPost,
                onDeleteComment: widget.onDeleteComment, // 追加
                onLikeComment: widget.onLikeComment, // 追加
                postComments: widget.postComments, // 追加
                onBlockUser: widget.onBlockUser,
                onReportComment: widget.onReportComment,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundImage: widget.currentUser.photoURL != null
                    ? NetworkImage(widget.currentUser.photoURL!)
                    : null,
                child: widget.currentUser.photoURL == null
                    ? const Icon(Icons.person)
                    : null,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    isEditing
                        ? TextField(
                            controller: _usernameController,
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              hintText: 'ユーザーネームを入力',
                            ),
                          )
                        : Text(
                            currentUsername,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                    // Anonymous ID表示・編集フィールド追加
                    const SizedBox(height: 8),
                    isEditing
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: _anonymousidController,
                                onChanged: _onAnonymousidChanged,
                                decoration: InputDecoration(
                                  border: const OutlineInputBorder(),
                                  hintText: 'Anonymous IDを入力（必須）',
                                  // ★追加：必須であることを示すアスタリスク
                                  labelText: 'Anonymous ID *',
                                  // ★追加：空の場合のエラー表示
                                  errorText:
                                      _anonymousidController.text
                                              .trim()
                                              .isEmpty &&
                                          isEditing
                                      ? 'Anonymous IDは必須です'
                                      : null,
                                  suffixIcon: isCheckingAnonymousid
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                '※ Anonymous IDは必須項目です。他のユーザーと重複できません。',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.orange,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          )
                        : Text(
                            'ID: $currentAnonymousid',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.grey,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                    // ★追加：フォロー・フォロワー情報をタップ可能にする
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => FollowListPage(
                                  targetUid: widget.currentUser.firebaseUid,
                                  currentUid: widget.currentUser.firebaseUid,
                                  listType: 'followers',
                                  authService: AuthService(), // 適切なインスタンスを渡す
                                  onUserTap: widget.onUserTap,
                                ),
                              ),
                            );
                          },
                          child: FutureBuilder<int>(
                            future: AuthService().getFollowerCount(
                              widget.currentUser.firebaseUid,
                            ),
                            builder: (context, snapshot) {
                              final count = snapshot.data ?? 0;
                              return Text(
                                '$count フォロワー',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Colors.blue,
                                  decoration: TextDecoration.underline,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 16),
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => FollowListPage(
                                  targetUid: widget.currentUser.firebaseUid,
                                  currentUid: widget.currentUser.firebaseUid,
                                  listType: 'following',
                                  authService: AuthService(), // 適切なインスタンスを渡す
                                  onUserTap: widget.onUserTap,
                                ),
                              ),
                            );
                          },
                          child: FutureBuilder<int>(
                            future: AuthService().getFollowerCount(
                              widget.currentUser.firebaseUid,
                            ),
                            builder: (context, snapshot) {
                              final count = snapshot.data ?? 0;
                              return Text(
                                '$count フォロー中',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Colors.blue,
                                  decoration: TextDecoration.underline,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(isEditing ? Icons.save : Icons.edit),
                onPressed: () {
                  if (isEditing) {
                    _updateProfile();
                  } else {
                    setState(() {
                      isEditing = true;
                    });
                  }
                },
              ),
              if (isEditing)
                IconButton(
                  icon: const Icon(Icons.cancel),
                  onPressed: () {
                    setState(() {
                      isEditing = false;
                      _usernameController.text = currentUsername;
                      _bioController.text = currentBio;
                      _anonymousidController.text = currentAnonymousid; // 追加
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          isEditing
              ? TextField(
                  controller: _bioController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: '自己紹介を入力してください',
                  ),
                )
              : Text(currentBio.isEmpty ? '自己紹介は未設定です' : currentBio),
        ],
      ),
    );
  }

  Widget _buildStats() {
    //あとで実装してもいいかも
    //   final totalLikes = userPosts.fold(0, (sum, p) => sum + p.likes);
    //   final totalShares = userPosts.fold(0, (sum, p) => sum + p.shares);
    final totalVotes = userPosts.fold(
      0,
      (sum, p) => sum + (p.truthVotes + p.lieVotes),
    );

    int correctVotes = 0;
    for (var post in userPosts) {
      if (post.actualTruth) {
        correctVotes += post.truthVotes;
      } else {
        correctVotes += post.lieVotes;
      }
    }
    final accuracy = totalVotes > 0 ? (correctVotes / totalVotes) * 100 : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildStatItem('投稿数', userPosts.length.toString()),
          //    _buildStatItem('いいね', totalLikes.toString()),
          //  _buildStatItem('シェア', totalShares.toString()),
          _buildStatItem('総得票数', totalVotes.toString()),
          _buildStatItem('正答率', '${accuracy.toStringAsFixed(1)}%'),
          FutureBuilder<double>(
            future: FirebaseVoteService.calculateUserVoteAccuracy(
              widget.currentUser.firebaseUid,
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return _buildStatItem('自分の正答率', '...');
              } else if (snapshot.hasError) {
                return _buildStatItem('自分の正答率', 'エラー');
              } else {
                final userAccuracy = snapshot.data ?? 0.0;
                return _buildStatItem(
                  '自分の正答率',
                  '${userAccuracy.toStringAsFixed(1)}%',
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        Text(label, style: const TextStyle(color: Colors.grey)),
      ],
    );
  }
}

// 投稿クラスの定義
class Post {
  final String firebasePid;
  final String content;
  final String explanation;
  final String truthComment;
  final String? anonymousId; // 追加：匿名ID
  final String lieComment;
  final bool actualTruth;
  final Timestamp? timestamp; // 修正: null許容にする
  final String username; // そのまま、fromJsonで ?? '' を使う
  final String? firebaseUid;
  final String? category; // 修正: null許容にする
  final bool deleted; // 追加: 論理削除フラグ
  final int truthVotes;
  final int lieVotes;
  final int comments;
  final int likes;
  final int reportCount; // 通報回数
  final int shares;
  final String? userVote;
  final bool userLiked;
  final bool revealed;
  final String? photoURL;
  final bool isPremium;

  Post({
    required this.firebasePid,
    required this.content,
    required this.explanation,
    required this.truthComment,
    required this.lieComment,
    required this.actualTruth,
    this.timestamp, // 修正: requiredを削除
    required this.username,
    required this.firebaseUid,
    required this.anonymousId,
    this.category, // 修正: requiredを削除
    required this.truthVotes,
    required this.lieVotes,
    required this.comments,
    required this.likes,
    required this.shares,
    this.userVote,
    required this.userLiked,
    required this.revealed,
    required this.photoURL,
    required this.deleted,
    required this.isPremium,
    this.reportCount = 0,
  });

  Post copyWith({
    String? firebasePid,
    String? content,
    String? explanation,
    String? truthComment,
    String? lieComment,
    bool? actualTruth,
    Timestamp? timestamp,
    String? username,
    String? firebaseUid,
    String? category,
    String? anonymousId,
    int? truthVotes,
    int? lieVotes,
    int? comments, // この行を追加
    int? likes, // この行を追加
    int? shares, // この行を追加
    String? userVote,
    bool? userLiked,
    bool? revealed,
    String? photoURL,
    bool? deleted,
    bool? isPremium,
    int? reportCount,
  }) {
    return Post(
      firebasePid: firebasePid ?? this.firebasePid,
      content: content ?? this.content,
      explanation: explanation ?? this.explanation,
      truthComment: truthComment ?? this.truthComment,
      lieComment: lieComment ?? this.lieComment,
      actualTruth: actualTruth ?? this.actualTruth,
      timestamp: timestamp ?? this.timestamp,
      username: username ?? this.username,
      anonymousId: anonymousId ?? this.anonymousId,
      firebaseUid: firebaseUid ?? this.firebaseUid,
      category: category ?? this.category,
      truthVotes: truthVotes ?? this.truthVotes,
      lieVotes: lieVotes ?? this.lieVotes,
      comments: comments ?? this.comments, // この行を修正
      likes: likes ?? this.likes, // この行を修正
      shares: shares ?? this.shares, // この行を修正
      userVote: userVote ?? this.userVote,
      userLiked: userLiked ?? this.userLiked,
      revealed: revealed ?? this.revealed,
      photoURL: photoURL ?? this.photoURL,
      deleted: deleted ?? this.deleted,
      isPremium: isPremium ?? this.isPremium,
      reportCount: reportCount ?? this.reportCount,
    );
  }

  factory Post.fromJson(Map<String, dynamic> json) {
    return Post(
      firebasePid: json['fireebase_pid'],
      content: json['content'],
      explanation: json['explanation'],
      truthComment: json['truth_comment'],
      lieComment: json['lie_comment'],
      actualTruth: json['is_truth'] == 1,
      timestamp: json['timestamp'] as Timestamp?, // 修正: as String? を追加
      anonymousId: json['anonymous_id'] as String?,
      username:
          json['username'] as String? ?? 'Unknown User', // 修正: nullの場合にデフォルト値
      firebaseUid: json['firebase_uid'],
      category: json['category'] as String? ?? 'other', // 修正: nullの場合にデフォルト値
      truthVotes: json['truth_votes'] ?? 0,
      lieVotes: json['lie_votes'] ?? 0,
      comments: json['comments_count'] ?? 0,
      likes: json['likes'] ?? 0,
      shares: json['shares_count'] ?? 0,
      userVote: json['user_vote'] as String?, // 修正: as String? を追加
      userLiked: json['userLiked'] ?? false,
      revealed: json['revealed'] ?? false,
      photoURL: json['photo_url'] ?? "",
      deleted: json['deleted'] ?? false,
      isPremium: json['is_premium'] ?? false,
      reportCount: json['reportCount'] ?? 0,
    );
  }

  factory Post.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;

    return Post(
      firebasePid: doc.id, // ← FirebaseのDocumentIDを使用
      content: data['content'] ?? '',
      explanation: data['explanation'] ?? '',
      truthComment: data['truth_comment'] ?? "",
      lieComment: data['lie_comment'] ?? "",
      actualTruth: data['actual_truth'] ?? false,
      timestamp: (data['timestamp'] as Timestamp?),
      username: data['username'] ?? 'Unknown User',
      anonymousId: data['anonymous_id'] as String?,
      firebaseUid: data['firebase_uid'],
      category: data['category'] as String? ?? 'other',
      truthVotes: data['truth_votes'] ?? 0,
      lieVotes: data['lie_votes'] ?? 0,
      comments: data['comments'] ?? 0,
      likes: data['likes'] ?? 0,
      shares: data['shares'] ?? 0,
      userVote: null, // 後で設定
      userLiked: false, // 後で設定
      revealed: data['revealed'] ?? false,
      photoURL: data['photo_url'] ?? "",
      deleted: data['deleted'] ?? false,
      isPremium: data['is_premium'] ?? false,
      reportCount: data['reportCount'] ?? 0,
    );
  }
}

// PostCard Widget
class PostCard extends StatelessWidget {
  final Post post;
  final String? currentUserFirebaseUid;
  final Function(String, String) onVote;
  final Function(String) onLike;
  final Function(String) onShare;
  final Function(String, String) onAddComment;
  final Function(String, String) onDeleteComment; // 追加
  final Function(String, String) onLikeComment; // 追加
  final Map<String, List<Comment>> postComments; // 追加
  final Function(String) onDeletePost;
  final Function(String, String) onEditPost;
  final Function(Post, String) getVotePercentage;
  final Function(String, String) onReportPost;
  final Map<String, bool> showComments;
  final Map<String, String> commentTexts;
  final Map<String, bool> showEditForm;
  final Map<String, String> editingTexts;
  final Function(String) onToggleComments;
  final Function(String, String) onCommentTextChanged;
  final Function(String) onToggleEditForm;
  final Function(String, String) onEditTextChanged;
  final Map<String, bool> revealStates;
  final Function(String) onUserTap;
  final bool Function(String)? isPremiumUser;
  final Function(String, String) onBlockUser; // 追加
  final Function(String, String, String) onReportComment; // 追加: コメント通報

  const PostCard({
    super.key,
    required this.post,
    this.currentUserFirebaseUid, // 追加
    required this.onVote,
    required this.onLike,
    required this.onShare,
    required this.onDeleteComment,
    required this.onAddComment,
    required this.onLikeComment,
    required this.postComments,
    required this.onReportPost,
    required this.onDeletePost, // 追加
    required this.onEditPost, // 追加
    required this.getVotePercentage,
    required this.showComments,
    required this.commentTexts,
    required this.showEditForm, // 追加
    required this.editingTexts, // 追加
    required this.onToggleComments,
    required this.onCommentTextChanged,
    required this.onToggleEditForm, // 追加
    required this.onEditTextChanged, // 追加
    required this.revealStates, // 追加
    required this.onUserTap,
    required this.onBlockUser,
    this.isPremiumUser,
    required this.onReportComment,
  });
  // プレミアムアイコンウィジェット

  Widget _buildPremiumIcon() {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Colors.amber, Colors.orange],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.amber.withOpacity(0.3),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Icon(Icons.star, color: Colors.white, size: 12),
    );
  }

  // ユーザー名とプレミアムアイコンを表示するウィジェット
  Widget _buildUsernameWithPremiumIcon(
    String firebaseUid,
    String username,
    String? anonymousId,
    bool isUserPremium,
  ) {
    return Row(
      children: [
        // ユーザー名部分
        Flexible(
          child: RichText(
            text: TextSpan(
              children: [
                // usernameは白色
                TextSpan(
                  text: username,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                // anonymousIdがある場合は薄い白色で表示
                if (anonymousId?.isNotEmpty == true)
                  TextSpan(
                    text: ' ($anonymousId)',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
              ],
            ),
          ),
        ),
        // プレミアムアイコン
        if (isUserPremium) ...[const SizedBox(width: 6), _buildPremiumIcon()],
      ],
    );
  }

  // 投票割合を計算するヘルパーメソッド
  Map<String, double> _calculateVotePercentages() {
    final totalVotes = post.truthVotes + post.lieVotes;
    if (totalVotes == 0) {
      return {'truth': 0.0, 'lie': 0.0};
    }
    return {
      'truth': (post.truthVotes / totalVotes) * 100,
      'lie': (post.lieVotes / totalVotes) * 100,
    };
  }

  // 投票結果バーウィジェット
  Widget _buildVoteResultBar() {
    final percentages = _calculateVotePercentages();
    final totalVotes = post.truthVotes + post.lieVotes;

    if (totalVotes == 0) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          // 投票結果のタイトル
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '投票結果',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // ラベル
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Trust ${percentages['truth']!.toStringAsFixed(1)}%',
                style: const TextStyle(
                  color: Colors.green,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Doubt ${percentages['lie']!.toStringAsFixed(1)}%',
                style: const TextStyle(
                  color: Colors.red,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          // 一本のプログレスバー
          Container(
            height: 24,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.grey.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Row(
                children: [
                  // Trust部分（緑）
                  if (percentages['truth']! > 0)
                    Expanded(
                      flex: post.truthVotes,
                      child: Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.green, Colors.teal],
                          ),
                        ),
                      ),
                    ),
                  // Doubt部分（赤）
                  if (percentages['lie']! > 0)
                    Expanded(
                      flex: post.lieVotes,
                      child: Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.red, Colors.redAccent],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommentItem(Comment comment, BuildContext context) {
    if (comment.deleted) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF374151).withOpacity(0.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text(
          '削除されたコメントです',
          style: TextStyle(
            color: Colors.grey,
            fontSize: 13,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF374151),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // コメントヘッダー
          Row(
            children: [
              CircleAvatar(
                backgroundColor: Colors.blueAccent,
                radius: 12,
                child: Text(
                  comment.username.length >= 2
                      ? comment.username.substring(comment.username.length - 2)
                      : comment.username,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: () => onUserTap(comment.firebaseUid),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        comment.username,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        DateFormat(
                          'MM/dd HH:mm',
                        ).format(_timestampToDateTime(comment.timestamp)),
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'delete') {
                    _showDeleteCommentDialog(context, comment);
                  } else if (value == 'report') {
                    _showReportCommentDialog(context, comment);
                  }
                },
                itemBuilder: (context) {
                  // コメント投稿者本人の場合は削除オプションのみ
                  if (currentUserFirebaseUid == comment.firebaseUid) {
                    return [
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline,
                              size: 16,
                              color: Colors.red,
                            ),
                            SizedBox(width: 8),
                            Text('削除', style: TextStyle(color: Colors.red)),
                          ],
                        ),
                      ),
                    ];
                  } else {
                    // 他のユーザーの場合は通報オプションのみ
                    return [
                      const PopupMenuItem(
                        value: 'report',
                        child: Row(
                          children: [
                            Icon(Icons.flag, size: 16, color: Colors.red),
                            SizedBox(width: 8),
                            Text('通報', style: TextStyle(color: Colors.red)),
                          ],
                        ),
                      ),
                    ];
                  }
                },
                icon: const Icon(Icons.more_vert, color: Colors.grey, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // コメント内容
          Text(
            comment.content,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          // コメントアクション（いいね）
          Row(
            children: [
              GestureDetector(
                onTap: () {
                  if (post.userVote == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('まずは投稿に投票してください')),
                    );
                    return;
                  }
                  onLikeComment(comment.firebasePid, comment.firebaseCid!);
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      comment.userLiked
                          ? Icons.favorite
                          : Icons.favorite_border,
                      color: comment.userLiked ? Colors.red : Colors.grey,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${comment.likes}',
                      style: TextStyle(
                        color: comment.userLiked ? Colors.red : Colors.grey,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // コメント削除確認ダイアログ
  void _showDeleteCommentDialog(BuildContext context, Comment comment) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: const Text('コメントを削除', style: TextStyle(color: Colors.white)),
        content: const Text(
          'このコメントを削除してもよろしいですか？',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              onDeleteComment(comment.firebasePid, comment.firebaseCid!);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('削除'),
          ),
        ],
      ),
    );
  }

  // 改善されたコメントセクション
  Widget _buildCommentsSection(BuildContext context) {
    final comments = postComments[post.firebasePid] ?? [];
    final isCommentsVisible = showComments[post.firebasePid] == true;

    print('_buildCommentsSection: ${post.firebasePid}');
    print('コメント数: ${comments.length}');
    print('表示状態: $isCommentsVisible');

    if (!isCommentsVisible) return const SizedBox.shrink();

    return Column(
      children: [
        const SizedBox(height: 16),
        const Divider(color: Colors.grey),
        const SizedBox(height: 16),

        // コメント入力フィールド
        Row(
          children: [
            Expanded(
              child: TextField(
                onChanged: (value) =>
                    onCommentTextChanged(post.firebasePid, value),
                decoration: InputDecoration(
                  hintText: 'コメントを追加...',
                  hintStyle: const TextStyle(color: Colors.grey),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Colors.grey.withValues(alpha: 0.3),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.indigoAccent),
                  ),
                  filled: true,
                  fillColor: const Color(0xFF2D3748),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                style: const TextStyle(color: Colors.white),
                maxLines: 3,
                minLines: 1,
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed:
                  (commentTexts[post.firebasePid]?.trim().isEmpty ?? true)
                  ? null
                  : () {
                      onAddComment(
                        post.firebasePid,
                        commentTexts[post.firebasePid]!,
                      );
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigoAccent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              child: const Text('投稿', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),

        const SizedBox(height: 16),

        // コメント一覧
        if (comments.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF2D3748),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: Text(
                'まだコメントがありません\n最初のコメントを投稿してみましょう！',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 14),
              ),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF2D3748),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                // コメント数表示
                Container(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.comment,
                        color: Colors.indigoAccent,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'コメント ${comments.length}件',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.grey, height: 1),
                // コメントリスト
                Container(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: comments
                        .map((comment) => _buildCommentItem(comment, context))
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // 通報理由のオプション
  static const List<Map<String, String>> reportReasons = [
    {'key': 'spam', 'label': 'スパム・迷惑行為'},
    {'key': 'harassment', 'label': 'ハラスメント・いじめ'},
    {'key': 'hate_speech', 'label': 'ヘイトスピーチ'},
    {'key': 'violence', 'label': '暴力的なコンテンツ'},
    {'key': 'sexual_content', 'label': '性的なコンテンツ'},
    {'key': 'false_information', 'label': '虚偽情報・誤解を招く内容'},
    {'key': 'copyright', 'label': '著作権侵害'},
    {'key': 'privacy', 'label': 'プライバシー侵害'},
    {'key': 'other', 'label': 'その他'},
  ];
  @override
  Widget build(BuildContext context) {
    final bool isRevealed =
        post.revealed || (revealStates[post.firebasePid] ?? false);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A202C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          // Header
          Row(
            children: [
              CircleAvatar(
                backgroundColor: Colors.indigoAccent,
                child: Text(
                  // anonymousIdがある場合はそれを表示、なければusernameの末尾2文字
                  post.anonymousId?.isNotEmpty == true
                      ? (post.anonymousId!.length >= 2
                            ? post.anonymousId!.substring(
                                post.anonymousId!.length - 2,
                              )
                            : post.anonymousId!)
                      : (post.username.length >= 2
                            ? post.username.substring(post.username.length - 2)
                            : post.username),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => onUserTap(post.firebaseUid!),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // プレミアムアイコン付きユーザー名
                      _buildUsernameWithPremiumIcon(
                        post.firebaseUid!,
                        post.username,
                        post.anonymousId,
                        post.isPremium,
                      ),
                      Text(
                        '${DateFormat('MM/dd HH:mm').format(post.timestamp!.toDate())}',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 投稿者本人のみに表示される編集・削除ボタン
              PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'edit') {
                    onToggleEditForm(post.firebasePid);
                  } else if (value == 'delete') {
                    // 削除確認ダイアログを表示
                    final shouldDelete = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        backgroundColor: const Color(0xFF2D3748),
                        title: const Text(
                          '投稿を削除',
                          style: TextStyle(color: Colors.white),
                        ),
                        content: const Text(
                          'この投稿を削除してもよろしいですか？',
                          style: TextStyle(color: Colors.white),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('キャンセル'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.red,
                            ),
                            child: const Text('削除'),
                          ),
                        ],
                      ),
                    );

                    // ダイアログでOKが押された場合のみ削除実行
                    if (shouldDelete == true) {
                      onDeletePost(post.firebasePid);
                    }
                  } else if (value == 'report') {
                    _showReportDialog(context);
                  } else if (value == 'block') {
                    _showBlockDialog(context);
                  }
                },
                itemBuilder: (context) {
                  // 投稿者本人の場合は編集・削除オプションを表示
                  if (currentUserFirebaseUid == post.firebaseUid) {
                    return [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit, size: 16, color: Colors.grey),
                            SizedBox(width: 8),
                            Text('編集'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete, size: 16, color: Colors.red),
                            SizedBox(width: 8),
                            Text('削除', style: TextStyle(color: Colors.red)),
                          ],
                        ),
                      ),
                    ];
                  } else {
                    // 他のユーザーの場合は通報オプションのみ表示
                    return [
                      const PopupMenuItem(
                        value: 'report',
                        child: Row(
                          children: [
                            Icon(Icons.flag, size: 16, color: Colors.red),
                            SizedBox(width: 8),
                            Text('通報', style: TextStyle(color: Colors.red)),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'block',
                        child: Row(
                          children: [
                            Icon(Icons.block, size: 16, color: Colors.red),
                            SizedBox(width: 8),
                            Text('ブロック', style: TextStyle(color: Colors.red)),
                          ],
                        ),
                      ),
                    ];
                  }
                },
                icon: const Icon(Icons.more_vert, color: Colors.grey),
              ),
            ],
          ),

          const SizedBox(height: 12),
          // Content
          if (showEditForm[post.firebasePid] == true)
            // 編集フォーム
            Column(
              children: [
                TextField(
                  onChanged: (value) =>
                      onEditTextChanged(post.firebasePid, value),
                  controller: TextEditingController(
                    text: editingTexts[post.firebasePid],
                  ),
                  decoration: InputDecoration(
                    hintText: '投稿内容を編集...',
                    hintStyle: const TextStyle(color: Colors.grey),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: const Color(0xFF2D3748),
                  ),
                  style: const TextStyle(color: Colors.white),
                  maxLines: 3,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => onToggleEditForm(post.firebasePid),
                      child: const Text('キャンセル'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => onEditPost(
                        post.firebasePid,
                        editingTexts[post.firebasePid] ?? '',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.indigoAccent,
                      ),
                      child: const Text('更新'),
                    ),
                  ],
                ),
              ],
            )
          else
            // 通常の投稿内容表示
            Text(
              post.content,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                height: 1.4,
              ),
            ),
          const SizedBox(height: 16),
          // Vote Section
          if (!isRevealed && post.userVote == null)
            Column(
              children: [
                const Text(
                  '真実か嘘か、あなたの予想は？',
                  style: TextStyle(color: Colors.grey, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          //投票したら真実を明かす

                          onVote(post.firebasePid, 'truth');
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Colors.green, Colors.teal],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Trust',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          onVote(post.firebasePid, 'lie');
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Colors.red, Colors.redAccent],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Doubt',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          // Vote Results
          if (post.truthVotes > 0 ||
              post.lieVotes > 0 ||
              post.userVote != null ||
              isRevealed) // 修正: reveal状態を正しく参照) // メソッド名を統一
            Column(
              children: [
                // Answer Reveal
                if (isRevealed) _buildVoteResultBar(),
                if (isRevealed) // 修正: reveal状態を正しく参照)) // メソッド名を統一
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors:
                            (post.userVote == 'truth' && post.actualTruth) ||
                                (post.userVote == 'lie' && !post.actualTruth)
                            ? [
                                Colors.green.withValues(alpha: 0.3),
                                Colors.teal.withValues(alpha: 0.3),
                              ]
                            : [
                                Colors.red.withValues(alpha: 0.3),
                                Colors.redAccent.withValues(alpha: 0.3),
                              ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color:
                            (post.userVote == 'truth' && post.actualTruth) ||
                                (post.userVote == 'lie' && !post.actualTruth)
                            ? Colors.green.withValues(alpha: 0.5)
                            : Colors.red.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          (post.userVote == 'truth' && post.actualTruth) ||
                                  (post.userVote == 'lie' && !post.actualTruth)
                              ? Icons.check_circle
                              : Icons.cancel,
                          color:
                              (post.userVote == 'truth' && post.actualTruth) ||
                                  (post.userVote == 'lie' && !post.actualTruth)
                              ? Colors.green
                              : Colors.red,
                          size: 32,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${post.actualTruth ? '真実！' : '嘘'}（あなたの投票：${post.userVote == 'truth' ? '真実' : '嘘'}）',
                          style: TextStyle(
                            color:
                                (post.userVote == 'truth' &&
                                        post.actualTruth) ||
                                    (post.userVote == 'lie' &&
                                        !post.actualTruth)
                                ? Colors.green
                                : Colors.red,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            (post.userVote == 'truth' && post.actualTruth) ||
                                    (post.userVote == 'lie' &&
                                        !post.actualTruth)
                                ? post.truthComment
                                : post.lieComment,
                            style: TextStyle(
                              color:
                                  (post.userVote == 'truth' &&
                                          post.actualTruth) ||
                                      (post.userVote == 'lie' &&
                                          !post.actualTruth)
                                  ? Colors.green
                                  : Colors.orange,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          post.explanation,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          // Action Buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              GestureDetector(
                onTap: () {
                  if (post.userVote == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('まずは投票してください')),
                    );
                    return;
                  }
                  onLike(post.firebasePid);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: post.userLiked
                        ? Colors.red.withOpacity(0.1)
                        : Colors.transparent,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        post.userLiked ? Icons.favorite : Icons.favorite_border,
                        color: post.userLiked ? Colors.red : Colors.grey,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${post.likes}',
                        style: TextStyle(
                          color: post.userLiked ? Colors.red : Colors.grey,
                          fontSize: 14,
                          fontWeight: post.userLiked
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  if (post.userVote == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('まずは投票してください')),
                    );
                    return;
                  }
                  onToggleComments(post.firebasePid);
                },
                child: Row(
                  children: [
                    const Icon(
                      Icons.comment_outlined,
                      color: Colors.grey,
                      size: 18,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${post.comments}',
                      style: const TextStyle(color: Colors.grey, fontSize: 14),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () {
                  if (post.userVote == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('まずは投票してください')),
                    );
                    return;
                  }
                  onShare(post.firebasePid);
                },
                child: Row(
                  children: [
                    const Icon(
                      Icons.share_outlined,
                      color: Colors.grey,
                      size: 18,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${post.shares}',
                      style: const TextStyle(color: Colors.grey, fontSize: 14),
                    ),
                  ],
                ),
              ),

              // 総投票数を追加
              Row(
                children: [
                  const Icon(
                    Icons.how_to_vote_outlined,
                    color: Colors.grey,
                    size: 18,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${post.truthVotes + post.lieVotes}',
                    style: const TextStyle(color: Colors.grey, fontSize: 14),
                  ),
                ],
              ),
            ],
          ),
          // Comments Section
          if (showComments[post.firebasePid] == true)
            Column(
              children: [
                // Comments List (placeholder for now)
                _buildCommentsSection(context),
              ],
            ),
        ],
      ),
    );
  }

  // 通報ダイアログを表示
  Future<void> _showReportDialog(BuildContext context) async {
    String? selectedReason;

    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF2D3748),
              title: const Text('投稿を通報', style: TextStyle(color: Colors.white)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '通報理由を選択してください：',
                    style: TextStyle(color: Colors.grey, fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 300),
                    child: SingleChildScrollView(
                      child: Column(
                        children: reportReasons.map((reason) {
                          return RadioListTile<String>(
                            title: Text(
                              reason['label']!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                            ),
                            value: reason['key']!,
                            groupValue: selectedReason,
                            activeColor: Colors.indigoAccent,
                            onChanged: (value) {
                              setState(() {
                                selectedReason = value;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '※通報内容は運営チームが確認し、適切な対応を行います。',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'キャンセル',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                ElevatedButton(
                  onPressed: selectedReason != null
                      ? () {
                          Navigator.pop(context);
                          onReportPost(post.firebasePid, selectedReason!);
                          _showReportConfirmation(context);
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('通報する'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // 通報完了の確認ダイアログ
  void _showReportConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2D3748),
          title: const Text('通報完了', style: TextStyle(color: Colors.white)),
          content: const Text(
            '通報を受け付けました。運営チームが内容を確認し、適切な対応を行います。ご協力いただきありがとうございます。',
            style: TextStyle(color: Colors.white),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'OK',
                style: TextStyle(color: Colors.indigoAccent),
              ),
            ),
          ],
        );
      },
    );
  }

  // ブロック確認ダイアログ
  Future<void> _showBlockDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2D3748),
          title: const Text('ユーザーをブロック', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${post.username}をブロックしますか？',
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
              const SizedBox(height: 16),
              const Text(
                'ブロックすると：',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '• 相手の投稿が表示されなくなります',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const Text(
                '• 相手のコメントが表示されなくなります',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const Text(
                '• お互いのフォロー関係が解除されます',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const Text(
                '• 相手はあなたをフォローできなくなります',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                onBlockUser(currentUserFirebaseUid!, post.firebaseUid!);
                _showBlockConfirmation(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: const Text('ブロックする'),
            ),
          ],
        );
      },
    );
  }

  // ブロック完了の確認ダイアログ
  void _showBlockConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2D3748),
          title: const Text('ブロック完了', style: TextStyle(color: Colors.white)),
          content: Text(
            '${post.username}をブロックしました。このユーザーの投稿やコメントは今後表示されません。',
            style: const TextStyle(color: Colors.white),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'OK',
                style: TextStyle(color: Colors.indigoAccent),
              ),
            ),
          ],
        );
      },
    );
  }

  DateTime _timestampToDateTime(dynamic timestamp) {
    if (timestamp == null) return DateTime.now();

    if (timestamp is Timestamp) {
      return timestamp.toDate();
    } else if (timestamp is String) {
      return DateTime.parse(timestamp);
    } else {
      return DateTime.now();
    }
  }

  Future<void> _showReportCommentDialog(
    BuildContext context,
    Comment comment,
  ) async {
    String? selectedReason;

    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF2D3748),
              title: const Text(
                'コメントを通報',
                style: TextStyle(color: Colors.white),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '通報理由を選択してください：',
                    style: TextStyle(color: Colors.grey, fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 300),
                    child: SingleChildScrollView(
                      child: Column(
                        children: reportReasons.map((reason) {
                          return RadioListTile<String>(
                            title: Text(
                              reason['label']!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                            ),
                            value: reason['key']!,
                            groupValue: selectedReason,
                            activeColor: Colors.indigoAccent,
                            onChanged: (value) {
                              setState(() {
                                selectedReason = value;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '※通報内容は運営チームが確認し、適切な対応を行います。',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'キャンセル',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                ElevatedButton(
                  onPressed: selectedReason != null
                      ? () {
                          Navigator.pop(context);
                          onReportComment(
                            comment.firebasePid,
                            comment.firebaseCid!,
                            selectedReason!,
                          );
                          _showReportCommentConfirmation(context);
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('通報する'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // コメント通報完了の確認ダイアログ
  void _showReportCommentConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2D3748),
          title: const Text('通報完了', style: TextStyle(color: Colors.white)),
          content: const Text(
            'コメントの通報を受け付けました。運営チームが内容を確認し、適切な対応を行います。ご協力いただきありがとうございます。',
            style: TextStyle(color: Colors.white),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'OK',
                style: TextStyle(color: Colors.indigoAccent),
              ),
            ),
          ],
        );
      },
    );
  }
}

class Comment {
  final String? firebaseCid; // Firestore document ID
  final String firebasePid; // 投稿のID
  final String firebaseUid; // コメント投稿者のUID
  final String username; // コメント投稿者のユーザー名
  final String content; // コメント内容
  final Timestamp timestamp; // 投稿日時
  final int likes; // いいね数
  final bool userLiked; // 現在のユーザーがいいねしているか
  final bool deleted; // 追加: 論理削除フラグ

  Comment({
    this.firebaseCid,
    required this.firebasePid,
    required this.firebaseUid,
    required this.username,
    required this.content,
    required this.timestamp,
    this.likes = 0,
    this.userLiked = false,
    this.deleted = false, // デフォルトは false
  });

  // Firestoreから取得したデータをCommentオブジェクトに変換
  factory Comment.fromFirestore(DocumentSnapshot doc, String postId) {
    final data = doc.data() as Map<String, dynamic>;
    return Comment(
      firebaseCid: doc.id,
      firebasePid: postId, // サブコレクションなので親のpostIdを渡す
      firebaseUid: data['firebaseUid'] ?? '',
      username: data['username'] ?? '',
      content: data['content'] ?? '',
      timestamp: data['timestamp'] ?? Timestamp.now(),
      likes: data['likes'] ?? 0,
      userLiked: data['userLiked'] ?? false,
      deleted: data['deleted'] ?? false, // 追加
    );
  }

  // CommentオブジェクトをFirestore用のMapに変換
  Map<String, dynamic> toFirestore() {
    return {
      // postIdは不要（サブコレクションなので親のpostで分かる）
      'firebaseUid': firebaseUid,
      'username': username,
      'content': content,
      'timestamp': timestamp,
      'likes': likes,
      'deleted': deleted, // 追加
    };
  }
}

// Firestore 投稿サービス: 投稿の作成・取得・削除・更新・投票などをまとめて管理
class FirebasePostService {
  // 投稿作成
  static Future<void> createPost({
    required String firebaseUid,
    required String username,
    required String content,
    required String explanation,
    required String truthComment,
    required String lieComment,
    required String category,
    required bool actualTruth,
    required String anonymousId,
    required bool isPremium,
  }) async {
    await _validateContent(content, explanation, truthComment, lieComment);
    final docRef = FirebaseFirestore.instance.collection('posts').doc();
    final postId = docRef.id;

    // 生成したIDを使用してドキュメントを作成
    await docRef.set({
      'firebase_pid': postId,
      'firebase_uid': firebaseUid,
      'username': username,
      'content': content,
      'explanation': explanation,
      'truth_comment': truthComment,
      'lie_comment': lieComment,
      'category': category,
      'actual_truth': actualTruth,
      'timestamp': FieldValue.serverTimestamp(),
      'truth_votes': 0,
      'lie_votes': 0,
      'total_votes': 0,
      'likes': 0,
      'shares': 0,
      'comments': 0,
      'revealed': false,
      'anonymous_id': anonymousId,
      'is_premium': isPremium,
    });
    print('投稿が作成されました。ID: $postId');
  }

  // 投稿通報数を取得（管理者機能）
  static Future<int> getPostReportCount(String postId) async {
    try {
      final reportsSnapshot = await FirebaseFirestore.instance
          .collection('reports')
          .where('type', isEqualTo: 'post')
          .where('targetId', isEqualTo: postId)
          .where('status', isEqualTo: 'pending')
          .get();

      return reportsSnapshot.docs.length;
    } catch (e) {
      print('投稿通報数取得エラー: $e');
      return 0;
    }
  }

  // ユーザーが特定の投稿を通報済みかチェック
  static Future<bool> hasUserReportedPost({
    required String postId,
    required String userId,
  }) async {
    try {
      final reportSnapshot = await FirebaseFirestore.instance
          .collection('reports')
          .where('type', isEqualTo: 'post')
          .where('targetId', isEqualTo: postId)
          .where('reporterId', isEqualTo: userId)
          .where('status', isEqualTo: 'pending')
          .limit(1)
          .get();

      return reportSnapshot.docs.isNotEmpty;
    } catch (e) {
      print('通報済みチェックエラー: $e');
      return false;
    }
  }

  // 投稿の詳細情報を取得（通報処理用）
  static Future<Map<String, dynamic>?> getPostForReport(String postId) async {
    try {
      final postDoc = await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .get();
      if (!postDoc.exists) {
        return null;
      }

      final data = postDoc.data() as Map<String, dynamic>;
      return {
        'postId': postId,
        'content': data['content'],
        'username': data['username'],
        'firebaseUid': data['firebase_uid'],
        'timestamp': data['timestamp'],
        'category': data['category'],
      };
    } catch (e) {
      print('投稿詳細取得エラー: $e');
      return null;
    }
  }

  // 通報理由の定義
  static const Map<String, String> reportReasons = {
    'spam': 'スパム・迷惑行為',
    'harassment': 'ハラスメント・いじめ',
    'hate_speech': 'ヘイトスピーチ',
    'violence': '暴力的なコンテンツ',
    'sexual_content': '性的なコンテンツ',
    'false_information': '虚偽情報・誤解を招く内容',
    'copyright': '著作権侵害',
    'privacy': 'プライバシー侵害',
    'inappropriate_content': '不適切なコンテンツ',
    'other': 'その他',
  };

  // 通報理由の表示名を取得
  static String getReportReasonText(String reason) {
    return reportReasons[reason] ?? 'その他';
  }

  // 投稿の論理削除（管理者機能との連携）
  static Future<bool> markPostAsDeleted({
    required String postId,
    required String adminUserId,
    String? deleteReason,
  }) async {
    try {
      await FirebaseFirestore.instance.collection('posts').doc(postId).update({
        'deleted': true,
        'deletedAt': FieldValue.serverTimestamp(),
        'deletedBy': adminUserId,
        'deleteReason': deleteReason ?? '',
      });

      print('投稿を論理削除しました: $postId');
      return true;
    } catch (e) {
      print('投稿論理削除エラー: $e');
      return false;
    }
  }

  // 投稿の復旧（管理者機能との連携）
  static Future<bool> restorePost({
    required String postId,
    required String adminUserId,
  }) async {
    try {
      await FirebaseFirestore.instance.collection('posts').doc(postId).update({
        'deleted': false,
        'restoredAt': FieldValue.serverTimestamp(),
        'restoredBy': adminUserId,
      });

      print('投稿を復旧しました: $postId');
      return true;
    } catch (e) {
      print('投稿復旧エラー: $e');
      return false;
    }
  }

  // 投稿通報機能
  static Future<bool> reportPost({
    required String postId,
    required String reporterId,
    required String reason,
    String? additionalInfo,
  }) async {
    try {
      // 投稿の存在確認
      final postDoc = await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .get();
      if (!postDoc.exists) {
        print('投稿通報エラー: 投稿が存在しません ($postId)');
        return false;
      }

      final postData = postDoc.data() as Map<String, dynamic>;
      final reportedUserId = postData['firebase_uid'] as String?;

      if (reportedUserId == null) {
        print('投稿通報エラー: 投稿者IDが取得できません');
        return false;
      }

      // 重複通報チェック
      final existingReport = await FirebaseFirestore.instance
          .collection('reports')
          .where('type', isEqualTo: 'post')
          .where('targetId', isEqualTo: postId)
          .where('reporterId', isEqualTo: reporterId)
          .where('status', isEqualTo: 'pending')
          .get();

      if (existingReport.docs.isNotEmpty) {
        print('投稿通報エラー: 既に通報済みです');
        return false;
      }

      // 通報レポートを作成
      await FirebaseFirestore.instance.collection('reports').add({
        'type': 'post',
        'reportedPostId': postId, // 修正: targetId → reportedPostId
        'reportedUserId': reportedUserId,
        'reporterUserId': reporterId, // 修正: reporterId → reporterUserId
        'reason': reason,
        'additionalInfo': additionalInfo ?? '',
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'pending', // pending, reviewing, resolved, dismissed
        'resolved': false,
      });

      print('投稿通報成功: $postId');
      return true;
    } catch (e) {
      print('投稿通報エラー: $e');
      return false;
    }
  }

  // チュートリアル用データをFirebaseに初期化するメソッド（開発時に一度実行）
  static Future<void> initializeTutorialData() async {
    try {
      final firestore = FirebaseFirestore.instance; // この行を追加
      final tutorialData = [
        {
          'firebase_pid': 'tutorial_1',
          'content': 'ようこそ！ここはタイムラインです。他のユーザーの投稿を見ることができます。',
          'explanation': 'これはチュートリアル用の投稿です。実際の投稿では、投稿者が真実か嘘かを明かします。',
          'truth_comment': 'よく分かりましたね！これは確かに真実でした。',
          'lie_comment': '残念！これは実は真実でした。',
          'actual_truth': true,
          'timestamp': Timestamp.now(),
          'username': 'チュートリアルガイド',
          'firebase_uid': 'tutorial_user_1',
          'category': 'daily',
          'truth_votes': 8,
          'lie_votes': 2,
          'comments': 0,
          'likes': 5,
          'shares': 1,
          'revealed': false,
          'photoURL': '',
          'tutorial_order': 1,
          'userVote': null,
        },
        {
          'firebase_pid': 'tutorial_2',
          'content': '私は昨日、偶然芸能人と同じエレベーターに乗りました！',
          'explanation': 'このような日常的な出来事について、真実か嘘かを予想してもらいます。',
          'truth_comment': '信じてくれてありがとう！本当に偶然でした。',
          'lie_comment': '騙されましたね！実は作り話でした。',
          'actual_truth': false,
          'timestamp': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(hours: 2)),
          ),
          'username': '日常語り',
          'firebase_uid': 'tutorial_user_2',
          'category': 'daily',
          'truth_votes': 12,
          'lie_votes': 8,
          'comments': 3,
          'likes': 15,
          'shares': 2,
          'revealed': false,
          'photoURL': '',
          'tutorial_order': 2,
          'userVote': null,
        },
        {
          'firebase_pid': 'tutorial_3',
          'content': '今朝、コンビニで100円拾いました。店員さんに届けたら、お礼にコーヒーをもらいました。',
          'explanation': '善意の行動について、実際に起こったことかどうかを判断してみてください。',
          'truth_comment': 'その通りです！小さな善意が返ってきました。',
          'lie_comment': 'おしい！実はこれ、本当の話でした。',
          'actual_truth': true,
          'timestamp': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(hours: 4)),
          ),
          'username': '善行マン',
          'firebase_uid': 'tutorial_user_3',
          'category': 'daily',
          'truth_votes': 15,
          'lie_votes': 5,
          'comments': 7,
          'likes': 22,
          'shares': 3,
          'revealed': false,
          'photoURL': '',
          'tutorial_order': 3,
          'userVote': null,
        },
        {
          'firebase_pid': 'tutorial_4',
          'content':
              'カラスは実は記憶力が非常に良く、人間の顔を覚えて恨みを持つことがあります。攻撃されたカラスは、その人を何年も覚えていて仲間にも教えるそうです。',
          'explanation': '動物に関する興味深い豆知識。本当かどうか判断してみてください。',
          'truth_comment': '正解！カラスの記憶力と社会性は科学的に証明されています。',
          'lie_comment': '残念！これは実際の研究で明らかになった事実です。',
          'actual_truth': true,
          'timestamp': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(hours: 6)),
          ),
          'username': '動物博士',
          'firebase_uid': 'tutorial_user_4',
          'category': 'trivia',
          'truth_votes': 14,
          'lie_votes': 6,
          'comments': 9,
          'likes': 28,
          'shares': 5,
          'revealed': false,
          'photoURL': '',
          'tutorial_order': 4,
          'userVote': null,
        },
        {
          'firebase_pid': 'tutorial_5',
          'content': 'バナナは実は果物ではなく草の実です。バナナの木に見えるものは実は茎で、世界最大の草本植物なんです。',
          'explanation': '食べ物に関する驚きの事実。常識を覆すような内容ですが、本当でしょうか？',
          'truth_comment': '素晴らしい！植物学的には確かにバナナは草の実です。',
          'lie_comment': '惜しい！意外ですが、これは植物学の事実なんです。',
          'actual_truth': true,
          'timestamp': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(hours: 8)),
          ),
          'username': '植物マニア',
          'firebase_uid': 'tutorial_user_5',
          'category': 'trivia',
          'truth_votes': 7,
          'lie_votes': 13,
          'comments': 15,
          'likes': 31,
          'shares': 8,
          'revealed': false,
          'photoURL': '',
          'tutorial_order': 5,
          'userVote': null,
        },
        {
          'firebase_pid': 'tutorial_6',
          'content': '電車で席を譲ろうとしたら、その人は私の中学時代の恩師でした。覚えていてくれて嬉しかったです。',
          'explanation': '心温まる再会の話。このような偶然は実際に起こりえるでしょうか？',
          'truth_comment': '素晴らしい洞察力！本当にあった心温まる出来事でした。',
          'lie_comment': '残念！これは作り話ではなく、実体験でした。',
          'actual_truth': true,
          'timestamp': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(hours: 10)),
          ),
          'username': '感謝の心',
          'firebase_uid': 'tutorial_user_6',
          'category': 'daily',
          'truth_votes': 18,
          'lie_votes': 4,
          'comments': 8,
          'likes': 25,
          'shares': 4,
          'revealed': false,
          'photoURL': '',
          'tutorial_order': 6,
          'userVote': null,
        },
      ];

      for (var data in tutorialData) {
        await firestore
            .collection('tutorial_posts')
            .doc(data['firebase_pid'] as String)
            .set(data);
      }

      print('チュートリアルデータの初期化完了');
    } catch (e) {
      print('チュートリアルデータ初期化エラー: $e');
      throw e; // エラーを再スローするか、適切な処理を行う
    }
  }

  static Future<List<Post>> fetchTutorialPosts({String? currentUserUid}) async {
    // FirebaseFirestoreインスタンスを直接取得
    final firestore = FirebaseFirestore.instance;

    // チュートリアル用のコレクションから取得
    final snapshot = await firestore
        .collection('tutorial_posts') // 専用のコレクション
        .orderBy('tutorial_order') // チュートリアル順序で並び替え
        .get();

    // 投稿データを取得
    List<Post> posts = snapshot.docs.map((doc) {
      final data = doc.data();
      return Post(
        firebasePid: data['firebase_pid'] ?? doc.id,
        content: data['content'] ?? '',
        explanation: data['explanation'] ?? '',
        truthComment: data['truth_comment'] ?? "",
        lieComment: data['lie_comment'] ?? "",
        actualTruth: data['actual_truth'] ?? false,
        timestamp: (data['timestamp'] as Timestamp?) ?? Timestamp.now(),
        username: data['username'] ?? 'チュートリアルガイド',
        firebaseUid: data['firebase_uid'] ?? 'tutorial_user',
        category: data['category'] ?? 'daily',
        truthVotes: data['truth_votes'] ?? 0,

        anonymousId: data['anonymous_id'] ?? '',
        lieVotes: data['lie_votes'] ?? 0,
        comments: data['comments'] ?? 0,
        likes: data['likes'] ?? 0,
        shares: data['shares'] ?? 0,
        userLiked: false,
        userVote: null,
        revealed: data['revealed'] ?? false,
        photoURL: data['photoURL'] ?? "",
        deleted: data['deleted'] ?? false,
        isPremium: data['is_premium'] ?? false,
      );
    }).toList();

    return posts;
  }

  // 特定ユーザーの投稿を取得
  static Future<List<Post>> fetchUserPosts({
    required String? firebaseUid,
    String? category,
  }) async {
    if (firebaseUid == null) return [];

    Query query = FirebaseFirestore.instance
        .collection('posts')
        .where('firebase_uid', isEqualTo: firebaseUid)
        .where('deleted', isEqualTo: false); // 削除されていない投稿のみ

    if (category != null && category != 'all') {
      query = query.where('category', isEqualTo: category);
    }

    final snapshot = await query.orderBy('timestamp', descending: true).get();

    return snapshot.docs.map((doc) {
      final data = doc.data() as Map<String, dynamic>;
      return Post(
        firebasePid: doc.id,
        content: data['content'] ?? '',
        explanation: data['explanation'] ?? '',
        truthComment: data['truth_comment'] ?? "",
        lieComment: data['lie_comment'] ?? "",
        actualTruth: data['actual_truth'] ?? false,
        timestamp: (data['timestamp'] as Timestamp?),
        username: data['username'] ?? '',
        firebaseUid: data['firebase_uid'],
        category: data['category'] ?? 'その他',
        truthVotes: data['truth_votes'] ?? 0,
        lieVotes: data['lie_votes'] ?? 0,
        comments: data['comments'] ?? 0,
        likes: data['likes'] ?? 0,
        shares: data['shares'] ?? 0,
        anonymousId: data['anonymous_id'],
        userVote: null,
        userLiked: false,
        revealed: data['revealed'] ?? false,
        photoURL: data['photoURL'] ?? "",
        deleted: data['deleted'] ?? false, // 追加
        isPremium: data['is_premium'] ?? false, // 追加
      );
    }).toList();
  }

  static Future<bool> deletePost(String postId, String currentUserId) async {
    try {
      final postCollection = FirebaseFirestore.instance.collection('posts');

      // 投稿の所有者確認
      final docSnapshot = await postCollection.doc(postId).get();

      if (!docSnapshot.exists) {
        throw Exception('投稿が見つかりません');
      }

      final postData = docSnapshot.data() as Map<String, dynamic>;
      final postOwnerId = postData['firebase_uid'];

      if (postOwnerId != currentUserId) {
        throw Exception('この投稿を削除する権限がありません');
      }

      // 論理削除実行（物理削除ではなく deleted フラグを true に）
      await postCollection.doc(postId).update({
        'deleted': true,
        'deleted_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      });

      // サブコレクションのクリーンアップは必要に応じて実装
      // （論理削除の場合は通常サブコレクションは残す）

      print('投稿論理削除成功: $postId');
      return true;
    } catch (e) {
      print('投稿論理削除エラー: $e');
      throw Exception('投稿の削除に失敗しました: $e');
    }
  }

  // 投稿更新（権限チェック付き）
  static Future<bool> updatePost({
    required String postId,
    required String content,
    required String currentUserId,
    String? category,
  }) async {
    try {
      await _validateContent(content, "");
      final postCollection = FirebaseFirestore.instance.collection('posts');

      // 投稿の所有者確認
      final docSnapshot = await postCollection.doc(postId).get();

      if (!docSnapshot.exists) {
        throw Exception('投稿が見つかりません');
      }

      final postData = docSnapshot.data() as Map<String, dynamic>;
      final postOwnerId = postData['firebase_uid'];

      if (postOwnerId != currentUserId) {
        throw Exception('この投稿を編集する権限がありません');
      }

      // 更新実行
      final updateData = {
        'content': content.trim(),
        'updated_at': FieldValue.serverTimestamp(),
      };

      if (category != null) {
        updateData['category'] = category;
      }

      await postCollection.doc(postId).update(updateData);
      print('Firestore投稿更新成功: $postId');
      return true;
    } catch (e) {
      if (e is InappropriateContentException) {
        rethrow; // 不適切単語例外はそのまま再スロー
      }
      print('Firestore投稿更新エラー: $e');
      throw Exception('投稿の更新に失敗しました: $e');
    }
  }

  static Future<void> _validateContent(
    String content,
    String explanation, [
    String? truthComment,
    String? lieComment,
  ]) async {
    final List<String> textsToCheck = [content, explanation];

    if (truthComment != null) textsToCheck.add(truthComment);
    if (lieComment != null) textsToCheck.add(lieComment);

    final allText = textsToCheck.join(' ');
    final foundWords = await InappropriateWordsService.checkInappropriateWords(
      allText,
    );

    if (foundWords.isNotEmpty) {
      throw InappropriateContentException(
        foundWords,
        '不適切な単語が検出されました: ${foundWords.join(', ')}',
      );
    }
  }

  // シェア
  static Future<void> sharePost(String postId) async {
    final docRef = FirebaseFirestore.instance.collection('posts').doc(postId);

    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      final current = snapshot.get('shares') ?? 0;
      transaction.update(docRef, {'shares': current + 1});
    });
  }
}

// Postモデルに追加するファクトリ（Firestoreドキュメントから生成）
extension PostFromFirestore on Post {
  static Post fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Post(
      firebasePid: data['firebase_pid'], // ← String型IDに対応
      content: data['content'] ?? '',
      explanation: data['explanation'] ?? '',
      truthComment: data['truth_comment'] ?? "",
      lieComment: data['lie_comment'] ?? "",
      actualTruth: data['actual_truth'] ?? false,
      timestamp: (data['timestamp'] as Timestamp?),
      username: data['username'] ?? 'Unknown',
      firebaseUid: data['firebase_uid'],
      anonymousId: data['anonymous_id'],
      category: data['category'],
      truthVotes: data['truth_votes'] ?? 0,
      lieVotes: data['lie_votes'] ?? 0,
      comments: data['comments'] ?? 0,
      likes: data['likes'] ?? 0,
      shares: data['shares'] ?? 0,
      userVote: null,
      userLiked: false,
      revealed: data['revealed'] ?? false,
      deleted: data['deleted'] ?? false,
      photoURL: data['photoURL'] ?? "",
      isPremium: data['is_premium'] ?? false,
    );
  }
}

class FirebaseLikeService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // いいね状態を切り替え
  // いいね状態を切り替え（サブコレクション版）
  static Future<void> toggleLike(String postId, String userId) async {
    print('=== いいね処理開始 ===');
    print('投稿ID: $postId');
    print('ユーザーID: $userId');

    final likeRef = _firestore
        .collection('posts')
        .doc(postId)
        .collection('likes')
        .doc(userId);

    final postRef = _firestore.collection('posts').doc(postId);

    await _firestore.runTransaction((transaction) async {
      final likeDoc = await transaction.get(likeRef);
      final postDoc = await transaction.get(postRef);

      if (!postDoc.exists) {
        throw Exception('Post not found');
      }
      final postData = postDoc.data() as Map<String, dynamic>;
      final currentLikes = postDoc.data()?['likes'] ?? 0;
      final postAuthorId = postData['firebase_uid']; // 投稿者IDを取得

      if (likeDoc.exists) {
        // いいねを削除
        print('いいね削除');
        transaction.delete(likeRef);
        transaction.update(postRef, {'likes': currentLikes - 1});
      } else {
        // いいねを追加
        print('いいね追加');
        transaction.set(likeRef, {
          'userId': userId,
          'timestamp': FieldValue.serverTimestamp(),
        });
        transaction.update(postRef, {'likes': currentLikes + 1});

        // 🔥 いいね通知を送信（自分の投稿以外）🔥
        if (userId != postAuthorId && postAuthorId != null) {
          print('いいね通知を送信中...');
          // トランザクション外で通知を送信
          Future.delayed(Duration.zero, () async {
            await NotificationService.notifyLike(
              toUserId: postAuthorId,
              fromUserId: userId,
              postId: postId,
            );
          });
        } else {
          print('通知スキップ理由: ${userId == postAuthorId ? "自分の投稿" : "投稿者ID不明"}');
        }
      }
    });

    print('✅ いいね処理完了');
  }

  // 特定の投稿リストに対するユーザーのいいね状態を一括取得（サブコレクション版）
  static Future<Map<String, bool>> getUserLikes(
    String userId,
    List<Post> posts,
  ) async {
    final Map<String, bool> userLikes = {};

    try {
      final List<String> postIds = posts
          .map((post) => post.firebasePid)
          .toList();

      if (postIds.isEmpty) {
        return userLikes;
      }

      // 各投稿のサブコレクションから並列で取得
      final List<Future<bool>> likeFutures = postIds.map((postId) {
        return isLikedByUser(postId, userId);
      }).toList();

      final List<bool> likeResults = await Future.wait(likeFutures);

      for (int i = 0; i < postIds.length; i++) {
        userLikes[postIds[i]] = likeResults[i];
      }
    } catch (e) {
      print('ユーザーいいね状態取得エラー: $e');
    }

    return userLikes;
  }

  // 特定の投稿に対するユーザーのいいね状態を確認（サブコレクション版）
  static Future<bool> isLikedByUser(String postId, String userId) async {
    try {
      final likeDoc = await _firestore
          .collection('posts')
          .doc(postId)
          .collection('likes')
          .doc(userId)
          .get();

      return likeDoc.exists;
    } catch (e) {
      print('いいね状態確認エラー: $e');
      return false;
    }
  }

  // より効率的な一括取得方法（Firestoreの制限に注意）
  static Future<Map<String, bool>> getUserLikesBatch(
    String userId,
    List<Post> posts,
  ) async {
    final Map<String, bool> userLikes = {};

    try {
      final List<String> postIds = posts
          .map((post) => post.firebasePid)
          .toList();

      if (postIds.isEmpty) {
        return userLikes;
      }

      // Firestoreのin演算子は最大10個までなので、バッチに分割
      const int batchSize = 10;

      for (int i = 0; i < postIds.length; i += batchSize) {
        final int end = (i + batchSize < postIds.length)
            ? i + batchSize
            : postIds.length;
        final List<String> batch = postIds.sublist(i, end);

        // collectionGroupクエリで特定の投稿に対するいいねのみを検索
        final QuerySnapshot likesSnapshot = await _firestore
            .collectionGroup('likes')
            .where('userId', isEqualTo: userId)
            .orderBy('timestamp')
            .get();

        // 結果をフィルタリング
        for (final doc in likesSnapshot.docs) {
          final postId = doc.reference.parent.parent?.id;
          if (postId != null && batch.contains(postId)) {
            userLikes[postId] = true;
          }
        }

        // バッチに含まれるが、いいねされていない投稿をfalseに設定
        for (final postId in batch) {
          userLikes.putIfAbsent(postId, () => false);
        }
      }
    } catch (e) {
      print('ユーザーいいね状態一括取得エラー: $e');
    }

    return userLikes;
  }
}

// 2. Firestore投票サービスクラス（reveal機能追加）
class FirebaseVoteService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // 3. 特定の投稿のuserVoteを取得する関数
  static Future<String?> getUserVoteForPost(
    String userId,
    String postId,
  ) async {
    try {
      final DocumentSnapshot voteSnapshot = await _firestore
          .collection('posts')
          .doc(postId)
          .collection('votes')
          .doc(userId)
          .get();

      if (voteSnapshot.exists) {
        final voteData = voteSnapshot.data() as Map<String, dynamic>;
        return voteData['vote_type']; // 'truth' or 'lie'
      }
      return null;
    } catch (e) {
      print('ユーザー投票取得エラー: $e');
      return null;
    }
  }

  static Future<double> calculateUserVoteAccuracy(String userId) async {
    try {
      // collectionGroupを使用してすべての投票を取得
      final votesSnapshot = await _firestore
          .collectionGroup('votes')
          .where('firebase_uid', isEqualTo: userId)
          .orderBy('timestamp')
          .get();

      if (votesSnapshot.docs.isEmpty) return 0.0;

      int correct = 0;
      int total = votesSnapshot.docs.length;

      for (var voteDoc in votesSnapshot.docs) {
        final voteData = voteDoc.data();
        final voteType = voteData['vote_type'];

        // 親投稿のIDを取得
        final postId = voteDoc.reference.parent.parent?.id;
        if (postId == null) continue;

        // 投稿データを取得
        final postSnapshot = await _firestore
            .collection('posts')
            .doc(postId)
            .get();

        if (postSnapshot.exists) {
          final postData = postSnapshot.data()!;
          final actualTruth = postData['actual_truth'];

          if ((actualTruth == true && voteType == 'truth') ||
              (actualTruth == false && voteType == 'lie')) {
            correct++;
          }
        }
      }

      return correct / total * 100.0;
    } catch (e) {
      print('正答率計算エラー: $e');
      return 0.0;
    }
  }

  static Future<bool> handleVote({
    required String postId,
    required String userId,
    required String voteType,
  }) async {
    try {
      await _firestore.runTransaction((transaction) async {
        final postRef = _firestore.collection('posts').doc(postId);
        final voteRef = _firestore
            .collection('posts')
            .doc(postId)
            .collection('votes')
            .doc(userId);

        // 現在の投稿データを取得
        final postSnapshot = await transaction.get(postRef);
        if (!postSnapshot.exists) {
          throw Exception('投稿が見つかりません');
        }

        final postData = postSnapshot.data() as Map<String, dynamic>;
        int currentTruthVotes = postData['truth_votes'] ?? 0;
        int currentLieVotes = postData['lie_votes'] ?? 0;

        // 既存の投票をチェック
        final existingVoteSnapshot = await transaction.get(voteRef);
        String? existingVoteType;

        if (existingVoteSnapshot.exists) {
          final existingVoteData =
              existingVoteSnapshot.data() as Map<String, dynamic>;
          existingVoteType = existingVoteData['vote_type'];

          // 既存投票を取り消し
          if (existingVoteType == 'truth') {
            currentTruthVotes = max(0, currentTruthVotes - 1);
          } else if (existingVoteType == 'lie') {
            currentLieVotes = max(0, currentLieVotes - 1);
          }
        }

        // 同じ投票タイプの場合は投票を取り消し、異なる場合は新しい投票を追加
        if (existingVoteType == voteType) {
          // 投票取り消し
          transaction.delete(voteRef);
        } else {
          // 新しい投票を追加
          if (voteType == 'truth') {
            currentTruthVotes++;
          } else if (voteType == 'lie') {
            currentLieVotes++;
          }

          // 投票記録を保存/更新（サブコレクション版）
          transaction.set(voteRef, {
            'firebase_uid': userId,
            'vote_type': voteType,
            'timestamp': FieldValue.serverTimestamp(),
          });
        }

        // 投稿の投票数を更新
        transaction.update(postRef, {
          'truth_votes': currentTruthVotes,
          'lie_votes': currentLieVotes,
          'total_votes': currentTruthVotes + currentLieVotes,
        });
      });

      // 投票後にreveal状態を設定
      await FirebaseRevealService.setRevealState(postId, userId);

      print('Firestore投票処理成功: $postId, $voteType');
      return true;
    } catch (e) {
      print('Firestore投票処理エラー: $e');
      return false;
    }
  }

  // 特定ユーザーの投票状態を取得（サブコレクション版）
  static Future<Map<String, String>> getUserVotes(String userId) async {
    try {
      // collectionGroupを使用してユーザーの全投票を取得
      final snapshot = await _firestore
          .collectionGroup('votes')
          .where('firebase_uid', isEqualTo: userId)
          .orderBy('timestamp')
          .get();

      Map<String, String> userVotes = {};
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final postId = doc.reference.parent.parent?.id;
        if (postId != null) {
          userVotes[postId] = data['vote_type'];
        }
      }

      return userVotes;
    } catch (e) {
      print('ユーザー投票取得エラー: $e');
      return {};
    }
  }

  // 投稿一覧を取得（ユーザーの投票状態とreveal状態も含む）
  static Future<List<Post>> fetchPostsWithUserVotes({
    String? category,
    String? currentUserUid,
  }) async {
    try {
      Query query = _firestore.collection('posts');

      if (category != null && category != 'all') {
        query = query.where('category', isEqualTo: category);
      }

      final snapshot = await query.orderBy('timestamp', descending: true).get();

      // 投稿データを取得
      List<Post> posts = snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Post(
          firebasePid: data['firebase_pid'] ?? doc.id,
          content: data['content'] ?? '',
          explanation: data['explanation'] ?? '',
          truthComment: data['truth_comment'] ?? "",
          lieComment: data['lie_comment'] ?? "",
          actualTruth: data['actual_truth'] ?? false,
          timestamp: (data['timestamp'] as Timestamp?),
          username: data['username'] ?? 'Unknown User',
          firebaseUid: data['firebase_uid'],
          category: data['category'] ?? 'その他',
          truthVotes: data['truth_votes'] ?? 0,
          lieVotes: data['lie_votes'] ?? 0,
          comments: data['comments'] ?? 0,
          likes: data['likes'] ?? 0,
          shares: data['shares'] ?? 0,
          deleted: data['deleted'] ?? false,
          anonymousId: data['anonymous_id'] ?? "",
          userVote: "", // 後で設定
          userLiked: false, // 後で設定
          revealed: false, // 後で設定（ユーザー個別のreveal状態）
          isPremium: data['is_premium'] ?? false,
          photoURL: data['photoURL'] ?? "",
        );
      }).toList();

      // 現在のユーザーの投票状態とreveal状態を取得
      if (currentUserUid != null) {
        final userVotes = await FirebaseVoteService.getUserVotes(
          currentUserUid,
        );
        final userLikes = await FirebaseLikeService.getUserLikes(
          currentUserUid,
          posts,
        );
        final postIds = posts.map((post) => post.firebasePid).toList();
        final userReveals = await FirebaseRevealService.getUserRevealStates(
          postIds,
          currentUserUid,
        );

        // 投稿にユーザーの状態を設定
        posts = posts.map((post) {
          return Post(
            firebasePid: post.firebasePid,
            content: post.content,
            explanation: post.explanation,
            truthComment: post.truthComment,
            lieComment: post.lieComment,
            actualTruth: post.actualTruth,
            timestamp: post.timestamp,
            username: post.username,
            firebaseUid: post.firebaseUid,
            category: post.category,
            truthVotes: post.truthVotes,
            lieVotes: post.lieVotes,
            comments: post.comments,
            likes: post.likes,
            deleted: post.deleted,
            anonymousId: post.anonymousId,
            shares: post.shares,
            userVote: userVotes[post.firebasePid], // ユーザーの投票状態
            userLiked: userLikes[post.firebasePid] ?? false, // ユーザーのいいね状態
            revealed: userReveals[post.firebasePid] ?? false, // ユーザーのreveal状態
            isPremium: post.isPremium,
            photoURL: post.photoURL,
          );
        }).toList();
      }

      return posts;
    } catch (e) {
      print('投稿取得エラー: $e');
      return [];
    }
  }

  // 投稿削除（投票データも削除）
  static Future<bool> deletePost(String postId, String currentUserId) async {
    try {
      await _firestore.runTransaction((transaction) async {
        final postRef = _firestore.collection('posts').doc(postId);

        // 投稿の所有者確認
        final postSnapshot = await transaction.get(postRef);
        if (!postSnapshot.exists) {
          throw Exception('投稿が見つかりません');
        }

        final postData = postSnapshot.data() as Map<String, dynamic>;
        final postOwnerId = postData['firebase_uid'];

        if (postOwnerId != currentUserId) {
          throw Exception('この投稿を削除する権限がありません');
        }

        // 投稿を削除
        transaction.delete(postRef);
      });

      // 関連する投票データも削除
      final votesSnapshot = await _firestore
          .collection('votes')
          .where('post_id', isEqualTo: postId)
          .get();

      final batch = _firestore.batch();
      for (var doc in votesSnapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();

      // 関連するrevealデータも削除
      await FirebaseRevealService.deleteRevealDataForPost(postId);

      print('投稿と関連投票データの削除成功: $postId');
      return true;
    } catch (e) {
      print('投稿削除エラー: $e');
      return false;
    }
  }

  // 投稿更新
  static Future<bool> updatePost({
    required String postId,
    required String content,
    required String currentUserId,
    String? category,
  }) async {
    try {
      await _firestore.runTransaction((transaction) async {
        final postRef = _firestore.collection('posts').doc(postId);

        // 投稿の所有者確認
        final postSnapshot = await transaction.get(postRef);
        if (!postSnapshot.exists) {
          throw Exception('投稿が見つかりません');
        }

        final postData = postSnapshot.data() as Map<String, dynamic>;
        final postOwnerId = postData['firebase_uid'];

        if (postOwnerId != currentUserId) {
          throw Exception('この投稿を編集する権限がありません');
        }

        // 更新実行
        final updateData = {
          'content': content.trim(),
          'updated_at': FieldValue.serverTimestamp(),
        };

        if (category != null) {
          updateData['category'] = category;
        }

        transaction.update(postRef, updateData);
      });

      print('投稿更新成功: $postId');
      return true;
    } catch (e) {
      print('投稿更新エラー: $e');
      return false;
    }
  }

  // 特定投稿の投票統計を取得（サブコレクション版）
  static Future<Map<String, int>> getPostVoteStats(String postId) async {
    try {
      final snapshot = await _firestore
          .collection('posts')
          .doc(postId)
          .collection('votes')
          .get();

      int truthVotes = 0;
      int lieVotes = 0;

      for (var doc in snapshot.docs) {
        final data = doc.data();
        if (data['vote_type'] == 'truth') {
          truthVotes++;
        } else if (data['vote_type'] == 'lie') {
          lieVotes++;
        }
      }

      return {
        'truth_votes': truthVotes,
        'lie_votes': lieVotes,
        'total_votes': truthVotes + lieVotes,
      };
    } catch (e) {
      print('投票統計取得エラー: $e');
      return {'truth_votes': 0, 'lie_votes': 0, 'total_votes': 0};
    }
  }

  // 修正：ランキング取得メソッドでユーザー状態を確実に設定
  static Future<List<Post>> fetchRankedPosts(
    String category, {
    String duration = '1h',
    String? currentUserUid,
  }) async {
    try {
      Query query = _firestore.collection('posts');

      // 時間範囲フィルタリング
      DateTime now = DateTime.now();
      DateTime startTime;

      if (duration == '1h') {
        startTime = now.subtract(const Duration(hours: 1));
      } else if (duration == '24h') {
        startTime = now.subtract(const Duration(hours: 24));
      } else if (duration == '1w') {
        startTime = now.subtract(const Duration(days: 7));
      } else {
        startTime = now.subtract(const Duration(days: 365));
      }

      query = query.where(
        'timestamp',
        isGreaterThanOrEqualTo: Timestamp.fromDate(startTime),
      );

      if (category != 'all') {
        query = query.where('category', isEqualTo: category);
      }

      final snapshot = await query.orderBy('timestamp', descending: true).get();

      List<Post> posts = snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Post(
          firebasePid: data['firebase_pid'] ?? doc.id,
          content: data['content'] ?? '',
          explanation: data['explanation'] ?? '',
          truthComment: data['truth_comment'] ?? "",
          lieComment: data['lie_comment'] ?? "",
          actualTruth: data['actual_truth'] ?? false,
          timestamp: (data['timestamp'] as Timestamp?),
          username: data['username'] ?? 'Unknown User',
          firebaseUid: data['firebase_uid'],
          category: data['category'] ?? 'その他',
          truthVotes: data['truth_votes'] ?? 0,
          lieVotes: data['lie_votes'] ?? 0,
          comments: data['comments'] ?? 0,
          deleted: data['deleted'] ?? false,
          anonymousId: data['anonymous_id'] ?? "",
          likes: data['likes'] ?? 0,
          shares: data['shares'] ?? 0,
          userVote: null, // 初期値
          userLiked: false, // 初期値
          revealed: false, // 初期値
          photoURL: data['photoURL'] ?? "",
          isPremium: data['is_premium'] ?? false,
        );
      }).toList();

      // ユーザーが存在する場合のみユーザー状態を取得
      if (currentUserUid != null && posts.isNotEmpty) {
        print('ユーザー状態取得開始: $currentUserUid');

        // 各サービスからユーザー状態を並列取得
        final Future<Map<String, String>> userVotesFuture = getUserVotes(
          currentUserUid,
        );
        final Future<Map<String, bool>> userLikesFuture =
            FirebaseLikeService.getUserLikes(currentUserUid, posts);
        final postIds = posts.map((post) => post.firebasePid).toList();
        final Future<Map<String, bool>> userRevealsFuture =
            FirebaseRevealService.getUserRevealStates(postIds, currentUserUid);

        // 並列実行で効率化
        final results = await Future.wait([
          userVotesFuture,
          userLikesFuture,
          userRevealsFuture,
        ]);

        final userVotes = results[0] as Map<String, String>;
        final userLikes = results[1] as Map<String, bool>;
        final userReveals = results[2] as Map<String, bool>;

        print(
          '取得完了 - 投票: ${userVotes.length}, いいね: ${userLikes.length}, reveal: ${userReveals.length}',
        );

        // 投稿にユーザーの状態を設定
        posts = posts.map((post) {
          return Post(
            firebasePid: post.firebasePid,
            content: post.content,
            explanation: post.explanation,
            truthComment: post.truthComment,
            lieComment: post.lieComment,
            actualTruth: post.actualTruth,
            timestamp: post.timestamp,
            username: post.username,
            firebaseUid: post.firebaseUid,
            category: post.category,
            truthVotes: post.truthVotes,
            lieVotes: post.lieVotes,
            comments: post.comments,
            deleted: post.deleted,
            anonymousId: post.anonymousId,
            likes: post.likes,
            shares: post.shares,
            userVote: userVotes[post.firebasePid], // ユーザーの投票状態
            userLiked: userLikes[post.firebasePid] ?? false, // ユーザーのいいね状態
            revealed: userReveals[post.firebasePid] ?? false, // ユーザーのreveal状態
            photoURL: post.photoURL,
            isPremium: post.isPremium,
          );
        }).toList();
      }

      // 投票数順に並べ替え
      posts.sort((a, b) {
        final totalVotesA = a.truthVotes + a.lieVotes;
        final totalVotesB = b.truthVotes + b.lieVotes;
        return totalVotesB.compareTo(totalVotesA);
      });

      return posts.take(50).toList();
    } catch (e) {
      print('ランキング取得エラー: $e');
      return [];
    }
  }
}

// 3. 新しいFirebaseRevealサービスクラス
class FirebaseRevealService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // reveal状態を設定（サブコレクション版）
  static Future<void> setRevealState(String postId, String userId) async {
    try {
      await _firestore
          .collection('posts')
          .doc(postId)
          .collection('reveals')
          .doc(userId)
          .set({
            'revealed': true,
            'revealed_at': FieldValue.serverTimestamp(),
            'firebase_uid': userId,
          });
      print('Reveal状態設定成功: $postId');
    } catch (e) {
      print('Reveal状態設定エラー: $e');
    }
  }

  // 特定投稿のreveal状態を取得
  static Future<bool> isRevealedByUser(String postId, String userId) async {
    try {
      final doc = await _firestore
          .collection('posts')
          .doc(postId)
          .collection('reveals')
          .doc(userId)
          .get();

      return doc.exists && doc.data()?['revealed'] == true;
    } catch (e) {
      print('Reveal状態取得エラー: $e');
      return false;
    }
  }

  // 複数投稿のreveal状態を一括取得
  static Future<Map<String, bool>> getUserRevealStates(
    List<String> postIds,
    String userId,
  ) async {
    try {
      Map<String, bool> revealStates = {};

      // 並列処理で効率化
      final List<Future<bool>> revealFutures = postIds.map((postId) {
        return isRevealedByUser(postId, userId);
      }).toList();

      final List<bool> revealResults = await Future.wait(revealFutures);

      for (int i = 0; i < postIds.length; i++) {
        revealStates[postIds[i]] = revealResults[i];
      }

      return revealStates;
    } catch (e) {
      print('複数Reveal状態取得エラー: $e');
      return {};
    }
  }

  // 投稿削除時のrevealデータクリーンアップ（サブコレクション版）
  static Future<void> deleteRevealDataForPost(String postId) async {
    try {
      final snapshot = await _firestore
          .collection('posts')
          .doc(postId)
          .collection('reveals')
          .get();

      final batch = _firestore.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();

      print('投稿のRevealデータ削除成功: $postId');
    } catch (e) {
      print('投稿のRevealデータ削除エラー: $e');
    }
  }
}

class FirebaseCommentService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  // コメント通報機能
  static Future<bool> reportComment({
    required String postId,
    required String commentId,
    required String reporterId,
    required String reason,
    String? additionalInfo,
  }) async {
    try {
      final commentDoc = await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc(commentId)
          .get();
      if (!commentDoc.exists) {
        print('Comment not found: $commentId');
        return false;
      }

      await _firestore.collection('reports').add({
        'type': 'comment',
        'targetId': commentId,
        'postId': postId, // 親投稿のIDも記録
        'reporterId': reporterId,
        'reason': reason,
        'additionalInfo': additionalInfo ?? '',
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'pending', // pending, reviewing, resolved, dismissed
        'resolved': false,
      });

      print('コメント通報成功: $commentId');
      return true;
    } catch (e) {
      print('コメント通報エラー: $e');
      return false;
    }
  }

  // コメント作成
  static Future<String?> createComment({
    required String postId,
    required String userId,
    required String username,
    required String content,
  }) async {
    try {
      final commentRef = _firestore
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc();

      await _firestore.runTransaction((transaction) async {
        // コメントを作成
        transaction.set(commentRef, {
          'firebaseUid': userId,
          'username': username,
          'content': content.trim(),
          'timestamp': FieldValue.serverTimestamp(),
          'likes': 0,
          'deleted': false,
        });
        final foundWords =
            await InappropriateWordsService.checkInappropriateWords(content);

        if (foundWords.isNotEmpty) {
          throw InappropriateContentException(
            foundWords,
            '不適切な単語が検出されました: ${foundWords.join(', ')}',
          );
        }
        // 投稿のコメント数を更新
        final postRef = _firestore.collection('posts').doc(postId);
        final postSnapshot = await transaction.get(postRef);

        if (postSnapshot.exists) {
          final currentComments = postSnapshot.data()?['comments'] ?? 0;
          transaction.update(postRef, {'comments': currentComments + 1});
        }
      });

      print('コメント作成成功: ${commentRef.id}');
      return commentRef.id;
    } catch (e) {
      print('コメント作成エラー: $e');
      return null;
    }
  }

  // コメントのいいね状態を確認する機能を追加
  static Future<bool> isCommentLikedByUser({
    required String postId,
    required String commentId,
    required String userId,
  }) async {
    try {
      final likeDoc = await _firestore
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc(commentId)
          .collection('likes')
          .doc(userId)
          .get();

      return likeDoc.exists;
    } catch (e) {
      print('コメントいいね状態確認エラー: $e');
      return false;
    }
  }

  // コメント取得時にユーザーのいいね状態も含める
  static Future<List<Comment>> getCommentsWithLikeStatus(
    String postId,
    String currentUserId,
  ) async {
    try {
      final snapshot = await _firestore
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .where('deleted', isEqualTo: false)
          .orderBy('timestamp', descending: false)
          .get();

      List<Comment> comments = [];

      for (final doc in snapshot.docs) {
        final isLiked = await isCommentLikedByUser(
          postId: postId,
          commentId: doc.id,
          userId: currentUserId,
        );

        final comment = Comment.fromFirestore(doc, postId);
        comments.add(
          Comment(
            firebaseCid: comment.firebaseCid,
            firebasePid: comment.firebasePid,
            firebaseUid: comment.firebaseUid,
            username: comment.username,
            content: comment.content,
            timestamp: comment.timestamp,
            likes: comment.likes,
            userLiked: isLiked, // 実際のいいね状態を設定
            deleted: comment.deleted,
          ),
        );
      }

      return comments;
    } catch (e) {
      print('コメント取得エラー: $e');
      return [];
    }
  }

  // コメント取得
  static Future<List<Comment>> getComments(String postId) async {
    try {
      final snapshot = await _firestore
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .where('deleted', isEqualTo: false)
          .orderBy('timestamp', descending: false)
          .get();

      return snapshot.docs.map((doc) {
        return Comment.fromFirestore(doc, postId);
      }).toList();
    } catch (e) {
      print('コメント取得エラー: $e');
      return [];
    }
  }

  // コメント削除（論理削除）
  static Future<bool> deleteComment({
    required String postId,
    required String commentId,
    required String currentUserId,
  }) async {
    try {
      await _firestore.runTransaction((transaction) async {
        final commentRef = _firestore
            .collection('posts')
            .doc(postId)
            .collection('comments')
            .doc(commentId);

        // コメントの所有者確認
        final commentSnapshot = await transaction.get(commentRef);
        if (!commentSnapshot.exists) {
          throw Exception('コメントが見つかりません');
        }

        final commentData = commentSnapshot.data() as Map<String, dynamic>;
        final commentOwnerId = commentData['firebaseUid'];

        if (commentOwnerId != currentUserId) {
          throw Exception('このコメントを削除する権限がありません');
        }

        // 論理削除実行
        transaction.update(commentRef, {
          'deleted': true,
          'deleted_at': FieldValue.serverTimestamp(),
        });

        // 投稿のコメント数を更新
        final postRef = _firestore.collection('posts').doc(postId);
        final postSnapshot = await transaction.get(postRef);

        if (postSnapshot.exists) {
          final currentComments = postSnapshot.data()?['comments'] ?? 0;
          transaction.update(postRef, {
            'comments': max(0, currentComments - 1),
          });
        }
      });

      print('コメント削除成功: $commentId');
      return true;
    } catch (e) {
      print('コメント削除エラー: $e');
      return false;
    }
  }

  // コメントいいね切り替え
  static Future<void> toggleCommentLike({
    required String postId,
    required String commentId,
    required String userId,
  }) async {
    try {
      final commentRef = _firestore
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc(commentId);

      final likeRef = commentRef.collection('likes').doc(userId);

      await _firestore.runTransaction((transaction) async {
        final likeDoc = await transaction.get(likeRef);
        final commentDoc = await transaction.get(commentRef);

        if (!commentDoc.exists) {
          throw Exception('Comment not found');
        }

        final currentLikes = commentDoc.data()?['likes'] ?? 0;

        if (likeDoc.exists) {
          // いいねを削除
          transaction.delete(likeRef);
          transaction.update(commentRef, {'likes': currentLikes - 1});
        } else {
          // いいねを追加
          transaction.set(likeRef, {
            'userId': userId,
            'timestamp': FieldValue.serverTimestamp(),
          });
          transaction.update(commentRef, {'likes': currentLikes + 1});
        }
      });
    } catch (e) {
      print('コメントいいね切り替えエラー: $e');
    }
  }
}

// FirebaseShareService（新規追加・サブコレクション版）
class FirebaseShareService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // シェア記録
  static Future<void> sharePost({
    required String postId,
    required String userId,
  }) async {
    try {
      await _firestore.runTransaction((transaction) async {
        final postRef = _firestore.collection('posts').doc(postId);
        final shareRef = _firestore
            .collection('posts')
            .doc(postId)
            .collection('shares')
            .doc();

        // シェア記録を作成
        transaction.set(shareRef, {
          'userId': userId,
          'timestamp': FieldValue.serverTimestamp(),
        });

        // 投稿のシェア数を更新
        final postSnapshot = await transaction.get(postRef);
        if (postSnapshot.exists) {
          final currentShares = postSnapshot.data()?['shares'] ?? 0;
          transaction.update(postRef, {'shares': currentShares + 1});
        }
      });

      print('シェア記録成功: $postId');
    } catch (e) {
      print('シェア記録エラー: $e');
    }
  }

  // シェア履歴取得
  static Future<List<Map<String, dynamic>>> getShareHistory(
    String postId,
  ) async {
    try {
      final snapshot = await _firestore
          .collection('posts')
          .doc(postId)
          .collection('shares')
          .orderBy('timestamp', descending: true)
          .limit(50)
          .get();

      return snapshot.docs.map((doc) {
        final data = doc.data();
        return {'userId': data['userId'], 'timestamp': data['timestamp']};
      }).toList();
    } catch (e) {
      print('シェア履歴取得エラー: $e');
      return [];
    }
  }
}

class OtherUserProfilePage extends StatefulWidget {
  final String targetUid;
  final String currentUid;
  final AuthService authService;
  // 追加：プロフィール機能に必要なコールバック
  final Function(String, String) onVote;
  final Function(String) onLike;
  final Function(String) onShare;
  final Function(String, String) onDeleteComment; // 追加
  final Function(String, String) onLikeComment; // 追加
  final Map<String, List<Comment>> postComments; // 追加
  final Function(String, String) onAddComment;
  final Function(String) onDeletePost;
  final Function(String, String) onEditPost;
  final Function(Post, String) getVotePercentage;
  final Map<String, bool> showComments;
  final Map<String, String> commentTexts;
  final Map<String, bool> showEditForm;
  final Map<String, String> editingTexts;
  final Map<String, bool> revealStates;
  final Function(String) onUserTap;
  final Function(String) onToggleComments;
  final Function(String, String) onCommentTextChanged;
  final Function(String) onToggleEditForm;
  final Function(String, String) onEditTextChanged;
  final Function(String, String) onReportPost;
  final Function(String, String) onBlockUser;
  final Function(String, String, String) onReportComment;

  const OtherUserProfilePage({
    super.key,
    required this.targetUid,
    required this.currentUid,
    required this.authService,
    required this.onVote,
    required this.onLike,
    required this.onShare,
    required this.onDeleteComment,
    required this.onAddComment,
    required this.onLikeComment,
    required this.postComments,
    required this.onDeletePost,
    required this.onEditPost,
    required this.getVotePercentage,
    required this.showComments,
    required this.commentTexts,
    required this.showEditForm,
    required this.editingTexts,
    required this.revealStates,
    required this.onUserTap,
    required this.onToggleComments,
    required this.onCommentTextChanged,
    required this.onToggleEditForm,
    required this.onEditTextChanged,
    required this.onReportPost,
    required this.onBlockUser,
    required this.onReportComment,
  });

  @override
  State<OtherUserProfilePage> createState() => _OtherUserProfilePageState();
}

class _OtherUserProfilePageState extends State<OtherUserProfilePage> {
  late Future<User> userFuture;
  bool _isFollowing = false;
  bool _isLoading = false;
  int _followerCount = 0;
  int _followingCount = 0;
  // 🔥 追加：重複処理防止フラグ 🔥
  final Set<String> _votingInProgress = <String>{};
  final Set<String> _likingInProgress = <String>{};

  // 追加：ユーザーの投稿を管理する変数
  List<Post> userPosts = [];
  bool isPostsLoading = true;

  // 追加：リアルタイム監視用
  StreamSubscription<DocumentSnapshot>? _userSubscription;
  StreamSubscription<QuerySnapshot>? _postsSubscription;

  @override
  void initState() {
    super.initState();
    _fetchFollowCounts();
    userFuture = fetchUser(widget.targetUid);
    _checkFollowingStatus();

    _loadUserPosts();
    _setupListeners();
  }

  @override
  void dispose() {
    _userSubscription?.cancel();
    _postsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadUserPosts() async {
    setState(() => isPostsLoading = true);

    try {
      print('=== ユーザー投稿読み込み開始 ===');
      print('対象ユーザー: ${widget.targetUid}');
      print('現在のユーザー: ${widget.currentUid}');

      // 既存のFirebaseVoteService.fetchPostsWithUserVotesを使用
      final allPosts = await FirebaseVoteService.fetchPostsWithUserVotes(
        currentUserUid: widget.currentUid,
      );

      print('全投稿数: ${allPosts.length}');

      // 対象ユーザーの投稿のみフィルタリング
      final filteredPosts = allPosts
          .where(
            (post) => post.firebaseUid == widget.targetUid && !post.deleted,
          )
          .toList();

      print('フィルタリング後の投稿数: ${filteredPosts.length}');

      // 🔥 デバッグ：各投稿のreveal状態を確認 🔥
      for (final post in filteredPosts) {
        print(
          '投稿 ${post.firebasePid}: revealed=${post.revealed}, userVote=${post.userVote}',
        );

        // 🔥 追加：個別にreveal状態を確認 🔥
        final individualReveal = await FirebaseRevealService.isRevealedByUser(
          post.firebasePid,
          widget.currentUid,
        );
        print('個別取得のreveal状態: $individualReveal');

        if (post.revealed != individualReveal) {
          print(
            '⚠️ reveal状態に不整合: post.revealed=${post.revealed}, individual=${individualReveal}',
          );
        }
      }

      if (mounted) {
        setState(() {
          userPosts = filteredPosts;
          isPostsLoading = false;
        });

        // 🔥 修正：正しいreveal状態を設定 🔥
        for (final post in filteredPosts) {
          // fetchPostsWithUserVotesで取得した状態を信頼する
          widget.revealStates[post.firebasePid] = post.revealed;
          print('widget.revealStates[${post.firebasePid}] = ${post.revealed}');
        }

        // コメントも読み込み
        for (final post in filteredPosts) {
          await _loadComments(post.firebasePid);
        }
      }
    } catch (e) {
      print('ユーザー投稿読み込みエラー: $e');
      if (mounted) {
        setState(() {
          isPostsLoading = false;
          userPosts = [];
        });
      }
    }
  }

  // 追加：コメント読み込みメソッド
  Future<void> _loadComments(String postId) async {
    try {
      final comments = await FirebaseCommentService.getCommentsWithLikeStatus(
        postId,
        widget.currentUid,
      );

      if (mounted) {
        setState(() {
          widget.postComments[postId] = comments;
        });
      }
    } catch (e) {
      print('コメント読み込みエラー: $e');
    }
  }

  Future<void> _handleVote(String postId, String voteType) async {
    // 🔥 処理中フラグを追加 🔥
    if (_votingInProgress.contains(postId)) {
      print('投票処理中のためスキップ: $postId');
      return;
    }

    try {
      _votingInProgress.add(postId); // 処理開始フラグ

      print('投票開始: $postId, $voteType, ユーザー: ${widget.currentUid}');

      // 投票処理実行
      final success = await FirebaseVoteService.handleVote(
        postId: postId,
        userId: widget.currentUid,
        voteType: voteType,
      );

      if (success && mounted) {
        // 🔥 修正：重複呼び出しを防ぐ 🔥
        await _refreshSinglePost(postId);

        // 親のコールバックも呼び出し（ただし、重複を避ける）
        // await widget.onVote(postId, voteType); // ←これをコメントアウト

        print('投票処理完了: $postId');
      }
    } catch (e) {
      print('投票処理エラー: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('投票に失敗しました: $e')));
      }
    } finally {
      _votingInProgress.remove(postId); // 処理終了フラグ
    }
  }

  Future<void> _refreshSinglePost(String postId) async {
    try {
      print('=== 単一投稿更新開始: $postId ===');

      final postIndex = userPosts.indexWhere((p) => p.firebasePid == postId);
      if (postIndex == -1) {
        print('投稿が見つかりません: $postId');
        return;
      }

      // 最新の投稿データを取得
      final postDoc = await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .get();

      if (!postDoc.exists) {
        print('Firestoreに投稿が存在しません: $postId');
        return;
      }

      // 🔥 各種状態を個別に取得してデバッグ 🔥
      final userVote = await FirebaseVoteService.getUserVoteForPost(
        widget.currentUid,
        postId,
      );
      final userLiked = await FirebaseLikeService.isLikedByUser(
        postId,
        widget.currentUid,
      );
      final revealed = await FirebaseRevealService.isRevealedByUser(
        postId,
        widget.currentUid, // 見る人のreveal状態
      );

      print(
        '取得した状態 - userVote: $userVote, userLiked: $userLiked, revealed: $revealed',
      );

      if (mounted) {
        final data = postDoc.data()!;
        final originalPost = userPosts[postIndex];

        // 更新された投稿オブジェクトを作成
        final updatedPost = Post(
          firebasePid: originalPost.firebasePid,
          content: originalPost.content,
          explanation: originalPost.explanation,
          truthComment: originalPost.truthComment,
          lieComment: originalPost.lieComment,
          actualTruth: originalPost.actualTruth,
          timestamp: originalPost.timestamp,
          username: originalPost.username,
          firebaseUid: originalPost.firebaseUid,
          category: originalPost.category,
          truthVotes: data['truth_votes'] ?? 0,
          lieVotes: data['lie_votes'] ?? 0,
          comments: data['comments'] ?? 0,
          likes: data['likes'] ?? 0,
          shares: data['shares'] ?? 0,
          deleted: originalPost.deleted,
          anonymousId: originalPost.anonymousId,
          userVote: userVote,
          userLiked: userLiked,
          revealed: revealed, // 🔥 見る人のreveal状態 🔥
          isPremium: originalPost.isPremium,
          photoURL: originalPost.photoURL,
        );

        setState(() {
          userPosts[postIndex] = updatedPost;
          // 🔥 widget の revealStates も更新 🔥
          widget.revealStates[postId] = revealed;
        });

        print('✅ 投稿状態更新完了: $postId, revealed=${revealed}');
      }
    } catch (e) {
      print('❌ 単一投稿更新エラー: $e');
    }
  }

  Future<void> _checkFollowingStatus() async {
    final isFollowing = await widget.authService.isFollowing(
      widget.currentUid,
      widget.targetUid,
    );
    if (mounted) {
      setState(() {
        _isFollowing = isFollowing;
      });
    }
  }

  Future<void> _fetchFollowCounts() async {
    final follower = await widget.authService.getFollowerCount(
      widget.targetUid,
    );
    final following = await widget.authService.getFollowingCount(
      widget.targetUid,
    );

    if (mounted) {
      setState(() {
        _followerCount = follower;
        _followingCount = following;
      });
    }
  }

  // 追加：リアルタイム監視を設定
  void _setupListeners() {
    // ユーザー情報の監視
    _userSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.targetUid)
        .snapshots()
        .listen((snapshot) {
          if (snapshot.exists && mounted) {
            // ユーザー情報が更新された場合の処理
            setState(() {
              userFuture = Future.value(
                User(
                  userId: snapshot.data()!['user_id'],
                  firebaseUid: snapshot.data()!['firebase_uid'],
                  username: snapshot.data()!['username'],
                  email: snapshot.data()!['email'],
                  photoURL: snapshot.data()!['photo_url'],
                  anonymousId: snapshot.data()!['anonymous_id'],
                  bio: snapshot.data()!['bio'],
                  subscription: snapshot.data()!['subscription'],
                  trialEndDate:
                      (snapshot.data()!['trial_end_date'] as Timestamp?)
                          ?.toDate(),
                  createdAt: (snapshot.data()!['created_at'] as Timestamp)
                      .toDate(),
                  updatedAt: (snapshot.data()!['updated_at'] as Timestamp)
                      .toDate(),
                ),
              );
            });
          }
        });

    // 投稿の監視は削除（_loadUserPostsで手動管理する方が確実）
  }

  Future<User> fetchUser(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      if (!doc.exists) {
        throw Exception('User not found');
      }

      final data = doc.data()!;
      return User(
        userId: data['user_id'],
        firebaseUid: data['firebase_uid'],
        username: data['username'],
        email: data['email'],
        photoURL: data['photo_url'],
        anonymousId: data['anonymous_id'],
        bio: data['bio'],
        subscription: data['subscription'],
        trialEndDate: (data['trial_end_date'] as Timestamp?)?.toDate(),
        createdAt: (data['created_at'] as Timestamp).toDate(),
        updatedAt: (data['updated_at'] as Timestamp).toDate(),
      );
    } catch (e) {
      throw Exception('Failed to fetch user: $e');
    }
  }

  // 2. フォロー機能の修正版（正しい通知パス）
  Future<void> toggleFollow(bool isFollowing) async {
    print('=== フォロー処理開始 ===');
    print('現在のフォロー状態: $isFollowing');
    print('現在のユーザー: ${widget.currentUid}');
    print('対象ユーザー: ${widget.targetUid}');

    // 自分自身をフォローできないようにする
    if (widget.currentUid == widget.targetUid) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('自分自身をフォローすることはできません')));
      return;
    }

    setState(() => _isLoading = true);

    try {
      if (isFollowing) {
        // フォロー解除
        print('フォロー解除処理');
        await widget.authService.unfollowUser(
          widget.currentUid,
          widget.targetUid,
        );
        await _deleteFollowNotification();
        setState(() {
          _followerCount = _followerCount - 1;
        });
      } else {
        // フォロー
        print('フォロー処理');
        await widget.authService.followUser(
          widget.currentUid,
          widget.targetUid,
        );

        // 🔥 修正：正しい通知パスで送信 🔥
        await _addFollowNotificationCorrect();

        setState(() {
          _followerCount = _followerCount + 1;
        });
      }

      setState(() {
        _isFollowing = !isFollowing;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isFollowing ? 'フォローを解除しました' : 'フォローしました')),
      );

      print('✅ フォロー処理完了');
    } catch (e) {
      print('❌ フォロー処理エラー: $e');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('エラーが発生しました: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // 3. 修正されたフォロー通知作成メソッド
  Future<void> _addFollowNotificationCorrect() async {
    try {
      print('=== 正しい通知作成開始 ===');
      print('送信先: ${widget.targetUid}');
      print('送信元: ${widget.currentUid}');

      // 送信元ユーザーの情報を取得
      final fromUserDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.currentUid)
          .get();

      String fromUsername = widget.currentUid; // デフォルト値
      if (fromUserDoc.exists) {
        fromUsername = fromUserDoc.data()!['username'] ?? widget.currentUid;
      }

      // users/{uid}/notifications サブコレクションに保存
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.targetUid)
          .collection('notifications')
          .add({
            'type': 'follow',
            'from': widget.currentUid,
            'fromUsername': fromUsername, // 追加：ユーザー名も保存
            'timestamp': FieldValue.serverTimestamp(),
            'read': false,
          });

      print('✅ 正しい通知作成完了');
    } catch (e) {
      print('❌ 通知作成エラー: $e');
    }
  }

  // 4. 修正されたフォロー通知削除メソッド
  Future<void> _deleteFollowNotification() async {
    try {
      print('=== フォロー通知削除開始 ===');

      // 🔥 修正：users/{uid}/notifications サブコレクションから削除 🔥
      final notifications = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.targetUid)
          .collection('notifications')
          .where('type', isEqualTo: 'follow')
          .where('from', isEqualTo: widget.currentUid)
          .get();

      final batch = FirebaseFirestore.instance.batch();
      for (var doc in notifications.docs) {
        batch.delete(doc.reference);
      }

      await batch.commit();
      print('✅ フォロー通知削除完了: ${notifications.docs.length}件');
    } catch (e) {
      print('❌ 通知削除エラー: $e');
    }
  }

  Future<void> _handleLike(String postId) async {
    // 🔥 処理中フラグを追加 🔥
    if (_likingInProgress.contains(postId)) {
      print('いいね処理中のためスキップ: $postId');
      return;
    }

    try {
      _likingInProgress.add(postId);

      // 親のコールバックを実行
      await widget.onLike(postId);

      // 投稿状態を更新
      await _refreshSinglePost(postId);
    } catch (e) {
      print('いいね処理エラー: $e');
    } finally {
      _likingInProgress.remove(postId);
    }
  }

  Future<void> _refreshData() async {
    await Future.wait([
      _loadUserPosts(),
      _fetchFollowCounts(),
      _checkFollowingStatus(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('プロフィール')),
      body: FutureBuilder<User>(
        future: userFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error, size: 64, color: Colors.red),
                  const SizedBox(height: 16),
                  Text('エラーが発生しました: ${snapshot.error}'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                        userFuture = fetchUser(widget.targetUid);
                        _loadUserPosts();
                      });
                    },
                    child: const Text('再試行'),
                  ),
                ],
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(child: Text('ユーザーが見つかりません'));
          }

          final user = snapshot.data!;

          return RefreshIndicator(
            onRefresh: _refreshData,
            child: ListView(
              children: [
                _buildHeader(user),
                _buildStats(),
                const SizedBox(height: 16),
                if (widget.currentUid != widget.targetUid) _buildFollowButton(),
                const SizedBox(height: 16),
                const Divider(),
                if (isPostsLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.0),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (userPosts.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.0),
                      child: Text('投稿がありません'),
                    ),
                  )
                else
                  // 修正：PostCardの投票処理を_handleVoteに接続
                  ...userPosts.map((post) {
                    // reveal状態を確実に取得
                    final isRevealed =
                        widget.revealStates[post.firebasePid] ?? post.revealed;

                    print(
                      'PostCard描画: ${post.firebasePid}, revealed=$isRevealed',
                    );

                    return PostCard(
                      key: ValueKey(post.firebasePid), // 🔥 Keyを追加 🔥
                      post: post.copyWith(
                        revealed: isRevealed,
                      ), // 🔥 確実にreveal状態を設定 🔥
                      currentUserFirebaseUid: widget.currentUid,
                      onVote: _handleVote,
                      onLike: _handleLike,
                      onShare: widget.onShare,
                      onAddComment: widget.onAddComment,
                      onDeletePost: widget.onDeletePost,
                      onEditPost: widget.onEditPost,
                      getVotePercentage: widget.getVotePercentage,
                      showComments: widget.showComments,
                      commentTexts: widget.commentTexts,
                      showEditForm: widget.showEditForm,
                      editingTexts: widget.editingTexts,
                      revealStates: widget.revealStates,
                      onUserTap: widget.onUserTap,
                      onToggleComments: widget.onToggleComments,
                      onCommentTextChanged: widget.onCommentTextChanged,
                      onToggleEditForm: widget.onToggleEditForm,
                      onEditTextChanged: widget.onEditTextChanged,
                      onReportPost: widget.onReportPost,
                      onDeleteComment: widget.onDeleteComment,
                      onLikeComment: widget.onLikeComment,
                      postComments: widget.postComments,
                      onBlockUser: widget.onBlockUser,
                      onReportComment: widget.onReportComment,
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(User user) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundImage:
                    user.photoURL != null && user.photoURL!.isNotEmpty
                    ? NetworkImage(user.photoURL!)
                    : null,
                child: user.photoURL == null || user.photoURL!.isEmpty
                    ? const Icon(Icons.person, size: 32)
                    : null,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.username,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => FollowListPage(
                                  targetUid: widget.targetUid,
                                  currentUid: widget.currentUid,
                                  listType: 'followers',
                                  authService: widget.authService,
                                  onUserTap: widget.onUserTap,
                                ),
                              ),
                            );
                          },
                          child: Text(
                            '$_followerCount フォロワー',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.blue,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => FollowListPage(
                                  targetUid: widget.targetUid,
                                  currentUid: widget.currentUid,
                                  listType: 'following',
                                  authService: widget.authService,
                                  onUserTap: widget.onUserTap,
                                ),
                              ),
                            );
                          },
                          child: Text(
                            '$_followingCount フォロー中',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.blue,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            user.bio?.isEmpty ?? true ? '自己紹介は未設定です' : user.bio!,
            style: const TextStyle(fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildStats() {
    final totalLikes = userPosts.fold(0, (sum, p) => sum + p.likes);
    final totalShares = userPosts.fold(0, (sum, p) => sum + p.shares);
    final totalVotes = userPosts.fold(
      0,
      (sum, p) => sum + (p.truthVotes + p.lieVotes),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildStatItem('投稿数', userPosts.length.toString()),
          _buildStatItem('いいね', totalLikes.toString()),
          _buildStatItem('シェア', totalShares.toString()),
          _buildStatItem('総得票数', totalVotes.toString()),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
      ],
    );
  }

  Widget _buildFollowButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _isLoading ? null : () => toggleFollow(_isFollowing),
          style: ElevatedButton.styleFrom(
            backgroundColor: _isFollowing ? Colors.grey : Colors.blue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: _isLoading
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Text(
                  _isFollowing ? 'フォロー解除' : 'フォローする',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
      ),
    );
  }
}

class FirebaseSubscriptionService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final firebase_auth.FirebaseAuth _auth = firebase_auth.FirebaseAuth.instance;
  static final Map<String, Subscription?> _subscriptionCache = {};
  static final Map<String, DateTime> _cacheTimestamps = {};
  static const Duration _cacheValidDuration = Duration(minutes: 3);
  // Firestoreコレクション名
  static const String _usersCollection = 'users';
  static const String _subscriptionsSubcollection = 'subscriptions';
  static final StreamController<String> _userSubscriptionChanges =
      StreamController<String>.broadcast();

  // ユーザーのサブスクリプション変更を監視するStream
  static Stream<String> get userSubscriptionChanges =>
      _userSubscriptionChanges.stream;
  // ユーザー作成・更新
  Future<void> createOrUpdateUser(User user) async {
    try {
      final userDoc = _firestore
          .collection(_usersCollection)
          .doc(user.firebaseUid);

      await userDoc.set({
        'user_id': user.userId,
        'firebase_uid': user.firebaseUid,
        'email': user.email,
        'username': user.username,
        'photo_url': user.photoURL,
        'anonymous_id': user.anonymousId,
        'bio': user.bio,
        'subscription': user.subscription?.toJson(),
        'trial_end_date': user.trialEndDate != null
            ? Timestamp.fromDate(user.trialEndDate!)
            : null,
        'created_at': Timestamp.fromDate(user.createdAt),
        'updated_at': Timestamp.fromDate(DateTime.now()),
      }, SetOptions(merge: true));
    } catch (e) {
      throw Exception('ユーザー作成・更新エラー: $e');
    }
  }

  // ユーザー取得（修正版 - より安全なエラーハンドリング）
  Future<User?> getUser(String firebaseUid) async {
    try {
      print('[DEBUG] getUserメソッド開始: firebaseUid=$firebaseUid');

      final doc = await _firestore
          .collection(_usersCollection)
          .doc(firebaseUid)
          .get();

      print('[DEBUG] Firestoreドキュメント取得: exists=${doc.exists}');

      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        print('[DEBUG] 取得した生データ: $data');

        // firebase_uidが含まれていない場合は追加
        final userData = {...data, 'firebase_uid': firebaseUid};

        // User.fromJsonを呼び出す前にサブスクリプションデータをチェック
        if (userData['subscription'] != null) {
          final subscriptionData = userData['subscription'];
          print('[DEBUG] サブスクリプションデータ: $subscriptionData');
          print('[DEBUG] サブスクリプションデータの型: ${subscriptionData.runtimeType}');

          if (subscriptionData is Map<String, dynamic>) {
            // 各フィールドの型をチェック
            subscriptionData.forEach((key, value) {
              print(
                '[DEBUG] subscription.$key: ${value?.runtimeType} = $value',
              );
            });
          }
        }

        final user = User.fromJson(userData);
        print('[DEBUG] User作成完了: ${user.firebaseUid}');
        return user;
      } else {
        print('[DEBUG] ドキュメントが存在しないかデータがnull');
        return null;
      }
    } catch (e, stackTrace) {
      print('[ERROR] ユーザー取得エラー: $e');
      print('[ERROR] Stack trace: $stackTrace');
      throw Exception('ユーザー取得エラー: $e');
    }
  }

  // 現在のユーザー取得
  Future<User?> getCurrentUser() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return null;

    return await getUser(currentUser.uid);
  }

  Future<void> createSubscription(Subscription subscription) async {
    try {
      final batch = _firestore.batch();

      final subscriptionData = {
        'subscription_id': subscription.subscriptionId,
        'user_id': subscription.userId,
        'plan': subscription.plan.toString().split('.').last,
        'status': subscription.status.toString().split('.').last,
        'start_date': Timestamp.fromDate(subscription.startDate!),
        'end_date': Timestamp.fromDate(subscription.endDate!),
        'price': subscription.price,
        'currency': subscription.currency,
        'external_subscription_id': subscription.externalSubscriptionId,
        'canceled_at': subscription.canceledAt != null
            ? Timestamp.fromDate(subscription.canceledAt!)
            : null,
      };

      // ユーザーのサブコレクションに追加
      final subscriptionRef = _firestore
          .collection(_usersCollection)
          .doc(subscription.userId)
          .collection(_subscriptionsSubcollection)
          .doc(subscription.subscriptionId);

      batch.set(subscriptionRef, subscriptionData);

      // 重要：ユーザードキュメントのsubscriptionフィールドを更新
      final userRef = _firestore
          .collection(_usersCollection)
          .doc(subscription.userId);

      batch.update(userRef, {
        'subscription': subscriptionData, // Timestamp形式で保存
        'updated_at': FieldValue.serverTimestamp(),
      });

      await batch.commit();

      // キャッシュを無効化し、変更を通知
      _invalidateUserCache(subscription.userId);
      _notifySubscriptionChange(subscription.userId);
      print('サブスクリプション作成完了: ${subscription.toJson()}'); // デバッグ用
    } catch (e) {
      print('サブスクリプション作成エラー詳細: $e');
      throw Exception('サブスクリプション作成エラー: $e');
    }
  }

  // サブスク更新

  // 既存のupdateSubscriptionメソッドを拡張
  Future<void> updateSubscription(
    String userId,
    String subscriptionId,
    Map<String, dynamic> updates,
  ) async {
    try {
      print('[DEBUG] updateSubscription開始 - userId: $userId');

      final batch = _firestore.batch();

      // 更新データを適切な形式に変換
      final processedUpdates = <String, dynamic>{};
      updates.forEach((key, value) {
        if (key == 'canceled_at' && value is String) {
          processedUpdates[key] = Timestamp.fromDate(DateTime.parse(value));
        } else if (key.endsWith('_date') && value is String) {
          processedUpdates[key] = Timestamp.fromDate(DateTime.parse(value));
        } else {
          processedUpdates[key] = value;
        }
      });

      // 現在のサブスクリプションデータを取得
      final subscriptionRef = _firestore
          .collection(_usersCollection)
          .doc(userId)
          .collection(_subscriptionsSubcollection)
          .doc(subscriptionId);

      final subscriptionDoc = await subscriptionRef.get();
      if (!subscriptionDoc.exists) {
        throw Exception('サブスクリプションが見つかりません');
      }

      final currentData = subscriptionDoc.data()!;
      final oldStatus = currentData['status'];
      final newStatus = processedUpdates['status'] ?? oldStatus;

      // プレミアム状態変更の詳細検出
      final wasActive = oldStatus == 'active';
      final isNowActive = newStatus == 'active';
      final premiumStatusChanged = wasActive != isNowActive;

      // サブスクリプション更新
      batch.update(subscriptionRef, {
        ...processedUpdates,
        'updated_at': FieldValue.serverTimestamp(),
      });

      // ユーザードキュメントのsubscriptionも更新
      final updatedSubscriptionData = {...currentData, ...processedUpdates};
      final userRef = _firestore.collection(_usersCollection).doc(userId);
      batch.update(userRef, {
        'subscription': updatedSubscriptionData,
        'updated_at': FieldValue.serverTimestamp(),
      });

      // プレミアム状態が変更された場合の投稿更新
      if (premiumStatusChanged) {
        final statusChangeType = wasActive && !isNowActive
            ? 'expired'
            : !wasActive && isNowActive
            ? 'activated'
            : 'changed';

        print(
          '[DEBUG] プレミアム状態変更: $oldStatus -> $newStatus ($statusChangeType)',
        );

        // 投稿のisPremiumフィールドを更新
        await _updateUserPostsPremiumStatus(userId, isNowActive, batch);

        // サブスクリプションが切れた場合の追加処理
        if (statusChangeType == 'expired') {
          await _handleSubscriptionExpiry(userId, batch);
        }
      }

      await batch.commit();

      // キャッシュを無効化し、変更を通知
      _invalidateUserCache(userId);
      _notifySubscriptionChange(userId);

      print('[DEBUG] サブスクリプション更新完了 - 投稿更新: $premiumStatusChanged');
    } catch (e, stackTrace) {
      print('[ERROR] サブスクリプション更新エラー: $e');
      print('[ERROR] Stack trace: $stackTrace');
      throw Exception('サブスクリプション更新エラー: $e');
    }
  }

  // サブスクリプション期限切れ時の追加処理
  Future<void> _handleSubscriptionExpiry(
    String userId,
    WriteBatch batch,
  ) async {
    try {
      print('[DEBUG] サブスクリプション期限切れ処理開始: $userId');

      // プレミアム限定コンテンツの処理
      await _handlePremiumContentOnExpiry(userId, batch);

      // ユーザー統計の更新
      await _updateUserStatsOnExpiry(userId, batch);

      // 通知の送信準備（実際の送信は別途実装）
      await _prepareExpiryNotification(userId);

      print('[DEBUG] サブスクリプション期限切れ処理完了: $userId');
    } catch (e) {
      print('[ERROR] サブスクリプション期限切れ処理エラー: $e');
    }
  }

  // プレミアム限定コンテンツの処理
  Future<void> _handlePremiumContentOnExpiry(
    String userId,
    WriteBatch batch,
  ) async {
    try {
      //未実装
    } catch (e) {
      print('[ERROR] プレミアム限定コンテンツ処理エラー: $e');
    }
  }

  // ユーザー統計の更新
  Future<void> _updateUserStatsOnExpiry(String userId, WriteBatch batch) async {
    try {
      final userStatsRef = _firestore.collection('user_stats').doc(userId);

      batch.update(userStatsRef, {
        'last_premium_expiry': FieldValue.serverTimestamp(),
        'premium_expiry_count': FieldValue.increment(1),
        'updated_at': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('[ERROR] ユーザー統計更新エラー: $e');
    }
  }

  // 期限切れ通知の準備
  Future<void> _prepareExpiryNotification(String userId) async {
    try {
      // 通知データをキューに追加
      //あとで実装します
    } catch (e) {
      print('[ERROR] 期限切れ通知準備エラー: $e');
    }
  }

  // サブスクリプションキャンセル（最適化版）
  Future<void> cancelSubscription(String userId, String subscriptionId) async {
    print('[DEBUG] サブスクリプションキャンセル開始: $userId');

    await updateSubscription(userId, subscriptionId, {
      'status': SubscriptionStatus.canceled.toString().split('.').last,
      'canceled_at': DateTime.now().toIso8601String(),
    });

    print('[DEBUG] サブスクリプションキャンセル完了');
  }

  // 投稿のプレミアム状態更新を最適化
  Future<void> _updateUserPostsPremiumStatus(
    String userId,
    bool isNowPremium,
    WriteBatch batch,
  ) async {
    try {
      // ページネーションで大量の投稿を処理
      const int batchSize = 500; // Firestoreのバッチ制限に合わせる
      DocumentSnapshot? lastDocument;

      do {
        Query query = _firestore
            .collection('posts')
            .where('firebase_uid', isEqualTo: userId)
            .limit(batchSize);

        if (lastDocument != null) {
          query = query.startAfterDocument(lastDocument);
        }

        final querySnapshot = await query.get();

        if (querySnapshot.docs.isEmpty) break;

        for (final doc in querySnapshot.docs) {
          batch.update(doc.reference, {'isPremium': isNowPremium});
        }

        lastDocument = querySnapshot.docs.last;
      } while (lastDocument != null);
    } catch (e) {
      print('[ERROR] 投稿のプレミアム状態更新エラー: $e');
      // エラーがあっても処理を続行
    }
  }

  // キャッシュ管理
  static void _invalidateUserCache(String userId) {
    _subscriptionCache.remove(userId);
    _cacheTimestamps.remove(userId);
  }

  static void _notifySubscriptionChange(String userId) {
    _userSubscriptionChanges.add(userId);
  }

  // キャッシュを使用したアクティブサブスクリプション取得
  Future<Subscription?> getActiveSubscription(String firebaseUid) async {
    // キャッシュチェック
    if (_subscriptionCache.containsKey(firebaseUid) &&
        _cacheTimestamps.containsKey(firebaseUid)) {
      final cacheTime = _cacheTimestamps[firebaseUid]!;
      if (DateTime.now().difference(cacheTime) < _cacheValidDuration) {
        return _subscriptionCache[firebaseUid];
      }
    }

    try {
      final querySnapshot = await _firestore
          .collection(_usersCollection)
          .doc(firebaseUid)
          .collection(_subscriptionsSubcollection)
          .where('status', isEqualTo: 'active')
          .limit(1)
          .get();

      Subscription? subscription;
      if (querySnapshot.docs.isNotEmpty) {
        subscription = Subscription.fromJson(querySnapshot.docs.first.data());
      }

      // キャッシュに保存
      _subscriptionCache[firebaseUid] = subscription;
      _cacheTimestamps[firebaseUid] = DateTime.now();

      return subscription;
    } catch (e) {
      throw Exception('アクティブサブスクリプション取得エラー: $e');
    }
  }

  // ユーザーのサブスクリプション履歴取得
  Future<List<Subscription>> getUserSubscriptions(String firebaseUid) async {
    try {
      final querySnapshot = await _firestore
          .collection(_usersCollection)
          .doc(firebaseUid)
          .collection(_subscriptionsSubcollection)
          .orderBy('start_date', descending: true)
          .get();

      return querySnapshot.docs
          .map((doc) => Subscription.fromJson(doc.data()))
          .toList();
    } catch (e) {
      throw Exception('サブスクリプション履歴取得エラー: $e');
    }
  }

  // 試用期間設定
  Future<void> setTrialEndDate(
    String firebaseUid,
    DateTime trialEndDate,
  ) async {
    try {
      await _firestore.collection(_usersCollection).doc(firebaseUid).update({
        'trial_end_date': Timestamp.fromDate(trialEndDate),
        'updated_at': Timestamp.fromDate(DateTime.now()),
      });
    } catch (e) {
      throw Exception('試用期間設定エラー: $e');
    }
  }

  // 期限切れサブスクリプションの一括処理（改良版）
  Future<void> updateExpiredSubscriptions() async {
    try {
      print('[DEBUG] 期限切れサブスクリプション一括更新開始');
      final now = DateTime.now();
      int totalProcessed = 0;

      // バッチ処理でメモリ効率を向上
      const int batchSize = 100;

      // 期限切れのアクティブサブスクリプションを効率的に検索
      final expiredQuery = _firestore
          .collectionGroup(_subscriptionsSubcollection)
          .where('status', isEqualTo: 'active')
          .where('end_date', isLessThan: Timestamp.fromDate(now))
          .limit(batchSize);

      QuerySnapshot querySnapshot = await expiredQuery.get();

      while (querySnapshot.docs.isNotEmpty) {
        final batch = _firestore.batch();
        final Set<String> affectedUsers = <String>{};

        for (final subscriptionDoc in querySnapshot.docs) {
          final subscriptionData =
              subscriptionDoc.data() as Map<String, dynamic>;
          final userId = subscriptionData['user_id'] as String;
          final subscriptionId = subscriptionData['subscription_id'] as String;

          affectedUsers.add(userId);

          // サブスクリプションを期限切れに更新
          batch.update(subscriptionDoc.reference, {
            'status': SubscriptionStatus.expired.toString().split('.').last,
            'updated_at': FieldValue.serverTimestamp(),
          });

          // ユーザードキュメントも更新
          final userRef = _firestore.collection(_usersCollection).doc(userId);
          batch.update(userRef, {
            'subscription': {
              ...subscriptionData,
              'status': SubscriptionStatus.expired.toString().split('.').last,
            },
            'updated_at': FieldValue.serverTimestamp(),
          });

          // 投稿のisPremiumをfalseに更新
          await _updateUserPostsPremiumStatus(userId, false, batch);

          // 期限切れ処理
          await _handleSubscriptionExpiry(userId, batch);

          totalProcessed++;
        }

        await batch.commit();

        // 影響を受けたユーザーのキャッシュを無効化
        for (final userId in affectedUsers) {
          _invalidateUserCache(userId);
          _notifySubscriptionChange(userId);
        }

        // 次のバッチを取得
        if (querySnapshot.docs.length < batchSize) {
          break; // 最後のバッチ
        }

        final lastDoc = querySnapshot.docs.last;
        querySnapshot = await expiredQuery.startAfterDocument(lastDoc).get();
      }

      print('[DEBUG] 期限切れサブスクリプション一括更新完了: ${totalProcessed}件処理');
    } catch (e) {
      print('[ERROR] 期限切れサブスクリプション一括更新エラー: $e');
      throw Exception('期限切れサブスクリプション一括更新エラー: $e');
    }
  }

  // キャッシュクリア（メモリ管理用）
  static void clearCache() {
    _subscriptionCache.clear();
    _cacheTimestamps.clear();
  }

  // 最適化されたリアルタイム監視（頻繁な呼び出しを制限）
  Stream<Subscription?> watchActiveSubscription(String firebaseUid) {
    return _firestore
        .collection(_usersCollection)
        .doc(firebaseUid)
        .collection(_subscriptionsSubcollection)
        .where('status', isEqualTo: 'active')
        .limit(1)
        .snapshots()
        .distinct() // 重複する更新を除外
        .map((snapshot) {
          Subscription? subscription;
          if (snapshot.docs.isNotEmpty) {
            subscription = Subscription.fromJson(snapshot.docs.first.data());
          }

          // キャッシュも更新
          _subscriptionCache[firebaseUid] = subscription;
          _cacheTimestamps[firebaseUid] = DateTime.now();

          return subscription;
        });
  }
}

// サブスク管理
class SubscriptionManager {
  final FirebaseSubscriptionService _service = FirebaseSubscriptionService();

  // プレミアムプランにアップグレード
  Future<User?> upgradeToPremium(
    String firebaseUid,
    String externalSubscriptionId,
  ) async {
    try {
      // 新しいサブスクリプション情報を作成
      final subscription = Subscription(
        subscriptionId: 'sub_${DateTime.now().millisecondsSinceEpoch}',
        userId: firebaseUid,
        plan: SubscriptionPlan.premium,
        status: SubscriptionStatus.active,
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 30)), // 1ヶ月後
        price: 100.0, // 正しい価格に修正
        currency: 'JPY',
        externalSubscriptionId: externalSubscriptionId,
      );

      await _service.createSubscription(subscription);
      print('サブスクリプション情報をFirestoreに保存しました');
      await Future.delayed(Duration(milliseconds: 500));
      // 重要：ユーザー情報を再取得して返す
      final updatedUser = await _service.getUser(firebaseUid);
      print('アップグレード後のユーザー情報: ${updatedUser?.subscription}'); // デバッグ用

      return updatedUser;
    } catch (e) {
      print('サブスクリプション登録エラー: $e');
      throw e;
    }
  }

  // ユーザーの権限チェック
  Future<bool> hasFeatureAccess(String firebaseUid, String featureName) async {
    final user = await _service.getUser(firebaseUid);
    if (user == null) return false;

    // プレミアム機能の場合
    if (featureName == 'premium_feature') {
      return user.isPremiumUser;
    }

    // ベーシック機能の場合
    if (featureName == 'basic_feature') {
      return user.currentPlan != SubscriptionPlan.free;
    }

    return true; // デフォルトは利用可能
  }
}

class FollowListPage extends StatefulWidget {
  final String targetUid;
  final String currentUid;
  final String listType; // 'followers' or 'following'
  final AuthService authService;
  final Function(String) onUserTap;

  const FollowListPage({
    super.key,
    required this.targetUid,
    required this.currentUid,
    required this.listType,
    required this.authService,
    required this.onUserTap,
  });

  @override
  State<FollowListPage> createState() => _FollowListPageState();
}

class _FollowListPageState extends State<FollowListPage> {
  List<User> users = [];
  bool isLoading = true;
  Map<String, bool> followingStatus = {};

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    try {
      List<String> userIds = [];

      if (widget.listType == 'followers') {
        userIds = await widget.authService.getFollowersList(widget.targetUid);
      } else {
        userIds = await widget.authService.getFollowingList(widget.targetUid);
      }

      List<User> loadedUsers = [];
      Map<String, bool> statusMap = {};

      for (String uid in userIds) {
        try {
          final user = await _fetchUser(uid);
          loadedUsers.add(user);

          // 現在のユーザーが各ユーザーをフォローしているかチェック
          if (uid != widget.currentUid) {
            statusMap[uid] = await widget.authService.isFollowing(
              widget.currentUid,
              uid,
            );
          }
        } catch (e) {
          print('ユーザー取得エラー: $e');
        }
      }

      if (mounted) {
        setState(() {
          users = loadedUsers;
          followingStatus = statusMap;
          isLoading = false;
        });
      }
    } catch (e) {
      print('リスト取得エラー: $e');
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<User> _fetchUser(String uid) async {
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();

    if (!doc.exists) {
      throw Exception('User not found');
    }

    final data = doc.data()!;
    return User(
      userId: data['user_id'],
      firebaseUid: data['firebase_uid'],
      username: data['username'],
      email: data['email'],
      photoURL: data['photo_url'],
      anonymousId: data['anonymous_id'],
      bio: data['bio'],
      subscription: data['subscription'],
      trialEndDate: (data['trial_end_date'] as Timestamp?)?.toDate(),
      createdAt: (data['created_at'] as Timestamp).toDate(),
      updatedAt: (data['updated_at'] as Timestamp).toDate(),
    );
  }

  Future<void> _toggleFollow(String targetUid) async {
    if (targetUid == widget.currentUid) return;

    final isCurrentlyFollowing = followingStatus[targetUid] ?? false;

    try {
      if (isCurrentlyFollowing) {
        await widget.authService.unfollowUser(widget.currentUid, targetUid);
      } else {
        await widget.authService.followUser(widget.currentUid, targetUid);
      }

      setState(() {
        followingStatus[targetUid] = !isCurrentlyFollowing;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isCurrentlyFollowing ? 'フォローを解除しました' : 'フォローしました'),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('エラーが発生しました: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.listType == 'followers' ? 'フォロワー' : 'フォロー中'),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : users.isEmpty
          ? Center(
              child: Text(
                widget.listType == 'followers'
                    ? 'フォロワーがいません'
                    : 'フォロー中のユーザーがいません',
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadUsers,
              child: ListView.builder(
                itemCount: users.length,
                itemBuilder: (context, index) {
                  final user = users[index];
                  final isFollowing =
                      followingStatus[user.firebaseUid] ?? false;
                  final isCurrentUser = user.firebaseUid == widget.currentUid;

                  return ListTile(
                    leading: CircleAvatar(
                      backgroundImage:
                          user.photoURL != null && user.photoURL!.isNotEmpty
                          ? NetworkImage(user.photoURL!)
                          : null,
                      child: user.photoURL == null || user.photoURL!.isEmpty
                          ? const Icon(Icons.person)
                          : null,
                    ),
                    title: Text(user.username),
                    subtitle: user.bio != null && user.bio!.isNotEmpty
                        ? Text(
                            user.bio!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    trailing: isCurrentUser
                        ? null
                        : SizedBox(
                            width: 100,
                            child: ElevatedButton(
                              onPressed: () => _toggleFollow(user.firebaseUid),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isFollowing
                                    ? Colors.grey
                                    : Colors.blue,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                              child: Text(
                                isFollowing ? '解除' : 'フォロー',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                    onTap: () {
                      widget.onUserTap(user.firebaseUid);
                    },
                  );
                },
              ),
            ),
    );
  }
}

//アプリ内の通知
class AppNotification {
  final String from;
  final String type;
  final String fromUsername; // 追加：送信者のユーザー名
  final String? postId;
  final Timestamp timestamp;
  final bool read;

  AppNotification({
    required this.from,
    required this.type,
    required this.fromUsername, // 追加

    required this.timestamp,
    this.postId,
    this.read = false,
  });

  factory AppNotification.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    String username = data['fromUsername'] ?? '';
    // fromUsernameがない場合は、fromフィールドからユーザー
    return AppNotification(
      from: data['from'],
      type: data['type'],
      fromUsername: username,
      postId: data['postId'],
      timestamp: data['timestamp'] ?? Timestamp.now(), // ← ここ重要
      read: data['read'] ?? false,
    );
  }
}

// 1. これはお知らせなどの全体通知
class AppNotificationall {
  final String id;
  final String title;
  final String content;
  final DateTime createdAt;
  final String adminUserId;
  final String adminUsername;
  final bool isImportant;
  final String targetType; // 'all', 'specific'
  final List<String>? targetUserIds; // 特定ユーザーの場合のUID一覧
  final bool isRead;
  final DateTime? readAt;

  AppNotificationall({
    required this.id,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.adminUserId,
    required this.adminUsername,
    required this.isImportant,
    required this.targetType,
    this.targetUserIds,
    this.isRead = false,
    this.readAt,
  });

  factory AppNotificationall.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return AppNotificationall(
      id: doc.id,
      title: data['title'] ?? '',
      content: data['content'] ?? '',
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      adminUserId: data['adminUserId'] ?? '',
      adminUsername: data['adminUsername'] ?? '',
      isImportant: data['isImportant'] ?? false,
      targetType: data['targetType'] ?? 'all',
      targetUserIds: data['targetUserIds'] != null
          ? List<String>.from(data['targetUserIds'])
          : null,
      isRead: data['isRead'] ?? false,
      readAt: data['readAt'] != null
          ? (data['readAt'] as Timestamp).toDate()
          : null,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'content': content,
      'createdAt': Timestamp.fromDate(createdAt),
      'adminUserId': adminUserId,
      'adminUsername': adminUsername,
      'isImportant': isImportant,
      'targetType': targetType,
      'targetUserIds': targetUserIds,
      'isRead': isRead,
      'readAt': readAt != null ? Timestamp.fromDate(readAt!) : null,
    };
  }
}

// デバッグ機能付きNotificationService
class NotificationService {
  static Future<void> createNotification({
    required String toUserId,
    required String fromUserId,
    required String type,
    String? postId,
  }) async {
    try {
      print('=== 通知作成開始 ===');
      print('送信先ユーザー: $toUserId');
      print('送信元ユーザー: $fromUserId');
      print('通知タイプ: $type');
      print('投稿ID: $postId');

      // 自分自身への通知は作成しない
      if (toUserId == fromUserId) {
        print('❌ 自分自身への通知のためスキップ');
        return;
      }

      // 現在のユーザー認証状態を確認
      final currentUser = firebase_auth.FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        print('❌ ユーザーが認証されていません');
        return;
      }
      print('✅ 認証済みユーザー: ${currentUser.uid}');

      // 送信先ユーザーの存在確認
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(toUserId)
          .get();

      if (!userDoc.exists) {
        print('❌ 送信先ユーザーが存在しません: $toUserId');
        return;
      }
      print('✅ 送信先ユーザー存在確認済み');

      // 送信元ユーザーの情報を取得（ユーザー名を取得するため）
      final fromUserDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(fromUserId)
          .get();

      String fromUsername = fromUserId; // デフォルト値
      if (fromUserDoc.exists) {
        fromUsername = fromUserDoc.data()!['username'] ?? fromUserId;
      }

      // 重複通知をチェック（特にフォロー通知）
      if (type == 'follow') {
        print('フォロー通知の重複チェック中...');
        final existingNotification = await FirebaseFirestore.instance
            .collection('users')
            .doc(toUserId)
            .collection('notifications')
            .where('from', isEqualTo: fromUserId)
            .where('type', isEqualTo: 'follow')
            .limit(1)
            .get();

        if (existingNotification.docs.isNotEmpty) {
          print('❌ 重複するフォロー通知をスキップ');
          return;
        }
        print('✅ 重複なし');
      }

      // 通知ドキュメントを作成
      print('通知ドキュメント作成中...');
      final notificationData = {
        'from': fromUserId,
        'fromUsername': fromUsername, // 追加：ユーザー名も保存'
        'type': type,
        'postId': postId,
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
      };

      print('通知データ: $notificationData');

      final docRef = await FirebaseFirestore.instance
          .collection('users')
          .doc(toUserId)
          .collection('notifications')
          .add(notificationData);

      print('✅ 通知作成成功: ${docRef.id}');
      print('パス: users/$toUserId/notifications/${docRef.id}');

      // 作成された通知を確認
      final createdDoc = await docRef.get();
      if (createdDoc.exists) {
        print('✅ 作成確認済み: ${createdDoc.data()}');
      } else {
        print('❌ 作成されたドキュメントが見つかりません');
      }
    } catch (e, stackTrace) {
      print('❌ 通知作成エラー: $e');
      print('スタックトレース: $stackTrace');

      // より詳細なエラー情報
      if (e is FirebaseException) {
        print('Firebase エラーコード: ${e.code}');
        print('Firebase エラーメッセージ: ${e.message}');
      }
    }
  }

  // テスト用の通知作成メソッド
  static Future<void> testNotification({
    required String toUserId,
    required String fromUserId,
  }) async {
    print('=== テスト通知作成 ===');
    await createNotification(
      toUserId: toUserId,
      fromUserId: fromUserId,
      type: 'test',
    );
  }

  // 通知一覧を確認するメソッド
  static Future<void> checkNotifications(String userId) async {
    try {
      print('=== 通知一覧確認: $userId ===');

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('notifications')
          .orderBy('timestamp', descending: true)
          .get();

      print('通知数: ${snapshot.docs.length}');

      for (var doc in snapshot.docs) {
        print('ID: ${doc.id}');
        print('データ: ${doc.data()}');
        print('---');
      }
    } catch (e) {
      print('❌ 通知確認エラー: $e');
    }
  }

  // 既存のメソッドもデバッグ機能付きに変更
  static Future<void> notifyFollow({
    required String toUserId,
    required String fromUserId,
  }) async {
    print('=== フォロー通知作成 ===');
    await createNotification(
      toUserId: toUserId,
      fromUserId: fromUserId,
      type: 'follow',
    );
  }

  static Future<void> notifyLike({
    required String toUserId,
    required String fromUserId,
    required String postId,
  }) async {
    print('=== いいね通知作成 ===');
    await createNotification(
      toUserId: toUserId,
      fromUserId: fromUserId,
      type: 'like',
      postId: postId,
    );
  }
}

class NotificationServiceglobal {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // 管理者が通知を送信
  static Future<bool> sendNotification({
    required String title,
    required String content,
    required String adminUserId,
    required String adminUsername,
    required bool isImportant,
    required String targetType,
    List<String>? targetUserIds,
  }) async {
    try {
      final batch = _firestore.batch();

      if (targetType == 'all') {
        // 全体通知の場合
        final notificationRef = _firestore
            .collection('global_notifications')
            .doc();

        batch.set(notificationRef, {
          'title': title,
          'content': content,
          'createdAt': FieldValue.serverTimestamp(),
          'adminUserId': adminUserId,
          'adminUsername': adminUsername,
          'isImportant': isImportant,
          'targetType': 'all',
          'active': true,
        });
      } else if (targetType == 'specific' && targetUserIds != null) {
        // 特定ユーザー通知の場合
        for (final userId in targetUserIds) {
          final notificationRef = _firestore
              .collection('users')
              .doc(userId)
              .collection('notifications')
              .doc();

          batch.set(notificationRef, {
            'title': title,
            'content': content,
            'createdAt': FieldValue.serverTimestamp(),
            'adminUserId': adminUserId,
            'adminUsername': adminUsername,
            'isImportant': isImportant,
            'targetType': 'specific',
            'isRead': false,
            'readAt': null,
          });
        }
      }

      await batch.commit();
      return true;
    } catch (e) {
      print('通知送信エラー: $e');
      return false;
    }
  }

  // ユーザーの通知を取得（全体通知 + 個人通知）
  static Future<List<AppNotificationall>> getUserNotifications(
    String userId,
  ) async {
    try {
      final List<AppNotificationall> notifications = [];

      // 1. 全体通知を取得
      final globalSnapshot = await _firestore
          .collection('global_notifications')
          .where('active', isEqualTo: true)
          .orderBy('createdAt', descending: true)
          .get();

      // ユーザーの既読状態を確認
      for (final doc in globalSnapshot.docs) {
        final globalData = doc.data();

        // ユーザーの既読状態を取得
        final readStatusDoc = await _firestore
            .collection('users')
            .doc(userId)
            .collection('notification_read_status')
            .doc(doc.id)
            .get();

        final isRead = readStatusDoc.exists
            ? (readStatusDoc.data()?['isRead'] as bool? ?? false)
            : false;
        final readAt =
            readStatusDoc.exists && readStatusDoc.data()?['readAt'] != null
            ? (readStatusDoc.data()!['readAt'] as Timestamp).toDate()
            : null;

        notifications.add(
          AppNotificationall(
            id: doc.id,
            title: globalData['title'],
            content: globalData['content'],
            createdAt: (globalData['createdAt'] as Timestamp).toDate(),
            adminUserId: globalData['adminUserId'],
            adminUsername: globalData['adminUsername'],
            isImportant: globalData['isImportant'] ?? false,
            targetType: 'all',
            isRead: isRead,
            readAt: readAt,
          ),
        );
      }

      // 2. 個人通知を取得
      final personalSnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('notifications')
          .orderBy('createdAt', descending: true)
          .get();

      for (final doc in personalSnapshot.docs) {
        notifications.add(AppNotificationall.fromFirestore(doc));
      }

      // 作成日時でソート
      notifications.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      return notifications;
    } catch (e) {
      print('通知取得エラー: $e');
      return [];
    }
  }

  // 通知を既読にする
  static Future<void> markAsRead(
    String userId,
    String notificationId,
    String targetType,
  ) async {
    try {
      if (targetType == 'all') {
        // 全体通知の既読状態を記録
        await _firestore
            .collection('users')
            .doc(userId)
            .collection('notification_read_status')
            .doc(notificationId)
            .set({'isRead': true, 'readAt': FieldValue.serverTimestamp()});
      } else {
        // 個人通知の既読状態を更新
        await _firestore
            .collection('users')
            .doc(userId)
            .collection('notifications')
            .doc(notificationId)
            .update({'isRead': true, 'readAt': FieldValue.serverTimestamp()});
      }
    } catch (e) {
      print('既読更新エラー: $e');
    }
  }

  // 未読の重要通知を取得
  static Future<List<AppNotificationall>> getUnreadImportantNotifications(
    String userId,
  ) async {
    try {
      final notifications = await getUserNotifications(userId);
      return notifications
          .where(
            (notification) => notification.isImportant && !notification.isRead,
          )
          .toList();
    } catch (e) {
      print('重要通知取得エラー: $e');
      return [];
    }
  }
}

class NotificationListPage extends StatefulWidget {
  final String currentUid;
  final Function(String) onUserTap; // 追加：ユーザータップ時のコールバック

  const NotificationListPage({
    Key? key,
    required this.currentUid,
    required this.onUserTap, // 追加
  }) : super(key: key);

  @override
  State<NotificationListPage> createState() => _NotificationListPageState();
}

class _NotificationListPageState extends State<NotificationListPage> {
  List<AppNotification> notifications = [];
  bool isLoading = true;

  Map<String, List<Comment>> postComments = {};
  Map<String, bool> showComments = {};
  Map<String, String> commentTexts = {};
  Map<String, bool> showEditForm = {};
  Map<String, String> editingTexts = {};
  Map<String, bool> revealStates = {};

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.currentUid)
          .collection('notifications')
          .orderBy('timestamp', descending: true)
          .get();

      final items = <AppNotification>[];

      // 非同期でユーザー名を取得するため、Futureのリストを作成
      final futures = snapshot.docs.map((doc) async {
        try {
          return await AppNotification.fromFirestore(doc);
        } catch (e) {
          print('通知変換エラー: $e');
          return null;
        }
      }).toList();

      final results = await Future.wait(futures);

      // nullでない項目のみを追加
      for (final result in results) {
        if (result != null) {
          items.add(result);
        }
      }

      if (mounted) {
        setState(() {
          notifications = items;
          isLoading = false;
        });
      }

      // 未読を既読に更新（安全に）
      for (var doc in snapshot.docs) {
        final data = doc.data();
        if ((data['read'] ?? false) == false) {
          doc.reference.update({'read': true});
        }
      }
    } catch (e) {
      print('通知読み込みエラー: $e');
      if (mounted) {
        setState(() {
          isLoading = false;
          notifications = [];
        });
      }
    }
  }

  String _buildMessage(AppNotification item) {
    switch (item.type) {
      case 'follow':
        return 'さんにフォローされました';
      case 'like':
        return 'さんにいいねされました';
      case 'vote_threshold':
        return 'あなたの投稿の投票が100を超えました！';
      case 'test':
        return 'さんからテスト通知です';
      default:
        return '新しい通知があります';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('通知')),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : notifications.isEmpty
          ? const Center(child: Text('通知はありません'))
          : ListView.builder(
              itemCount: notifications.length,
              itemBuilder: (context, index) {
                final item = notifications[index];
                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: ListTile(
                    leading: const Icon(
                      Icons.notifications,
                      color: Colors.blue,
                    ),
                    title: Row(
                      children: [
                        // ユーザー名部分をタップ可能にする
                        if (item.type != 'vote_threshold') ...[
                          GestureDetector(
                            onTap: () {
                              // ユーザーのプロフィールページに移動
                              widget.onUserTap(item.from);
                            },
                            child: Text(
                              item.fromUsername,
                              style: const TextStyle(
                                color: Colors.blue,
                                fontWeight: FontWeight.bold,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                          Text(_buildMessage(item)),
                        ] else
                          Text(_buildMessage(item)),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          timeAgo(item.timestamp.toDate()),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                        if (item.postId != null)
                          const Text(
                            '投稿を表示',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.blue,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                      ],
                    ),
                    trailing: item.read
                        ? null
                        : Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                          ),
                    onTap: item.postId != null
                        ? () {
                            // 投稿詳細に移動する処理
                            // 必要に応じて実装
                          }
                        : null,
                  ),
                );
              },
            ),
    );
  }

  String timeAgo(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'たった今';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分前';
    if (diff.inHours < 24) return '${diff.inHours}時間前';
    return '${diff.inDays}日前';
  }
}

// 4. 利用規約・プライバシーポリシー表示画面
class TermsPrivacyScreen extends StatefulWidget {
  final VoidCallback onAgree;
  final VoidCallback onDecline;
  final bool isViewOnlyMode; // 閲覧専用モードのフラグを追加
  const TermsPrivacyScreen({
    super.key,
    required this.onAgree,
    required this.onDecline,
    this.isViewOnlyMode = false, // デフォルトは初回ログイン時の動作
  });

  @override
  State<TermsPrivacyScreen> createState() => _TermsPrivacyScreenState();
}

class _TermsPrivacyScreenState extends State<TermsPrivacyScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  bool _termsScrolledToEnd = false;
  bool _privacyScrolledToEnd = false;
  ScrollController _termsScrollController = ScrollController();
  ScrollController _privacyScrollController = ScrollController();

  // Firebase からのデータ取得用
  String? _termsContent;
  String? _privacyContent;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    // 閲覧専用モードの場合はスクロール監視を無効化
    if (!widget.isViewOnlyMode) {
      _termsScrollController.addListener(_checkTermsScroll);
      _privacyScrollController.addListener(_checkPrivacyScroll);
    } else {
      // 閲覧専用モードの場合は最初から最後まで読んだ扱いにする
      _termsScrolledToEnd = true;
      _privacyScrolledToEnd = true;
    }

    // Firebase からデータを取得
    _loadTermsAndPrivacy();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _termsScrollController.dispose();
    _privacyScrollController.dispose();
    super.dispose();
  }

  Map<String, dynamic>? _termsData;
  Map<String, dynamic>? _privacyData;

  Future<void> _loadTermsAndPrivacy() async {
    try {
      final FirebaseFirestore firestore = FirebaseFirestore.instance;

      final results = await Future.wait([
        firestore.collection('legal_documents').doc('terms').get(),
        firestore.collection('legal_documents').doc('privacy').get(),
      ]);

      final termsDoc = results[0];
      final privacyDoc = results[1];

      if (termsDoc.exists && privacyDoc.exists) {
        setState(() {
          _termsData = termsDoc.data();
          _privacyData = privacyDoc.data();
          _termsContent = _termsData?['content'] as String?;
          _privacyContent = _privacyData?['content'] as String?;
          _isLoading = false;
        });

        // バージョン情報と変更内容をログ出力
        print('利用規約バージョン: ${_termsData?['version']}');
        print('変更概要: ${_termsData?['change_summary'] ?? 'なし'}');
        print('プライバシーポリシーバージョン: ${_privacyData?['version']}');
        print('変更概要: ${_privacyData?['change_summary'] ?? 'なし'}');
      } else {
        setState(() {
          _errorMessage = '利用規約またはプライバシーポリシーが見つかりません';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'データの読み込みに失敗しました: $e';
        _isLoading = false;
      });
    }
  }

  void _checkTermsScroll() {
    if (_termsScrollController.position.pixels >=
        _termsScrollController.position.maxScrollExtent - 50) {
      setState(() {
        _termsScrolledToEnd = true;
      });
    }
  }

  void _checkPrivacyScroll() {
    if (_privacyScrollController.position.pixels >=
        _privacyScrollController.position.maxScrollExtent - 50) {
      setState(() {
        _privacyScrolledToEnd = true;
      });
    }
  }

  bool get canAgree =>
      _termsScrolledToEnd && _privacyScrolledToEnd && !_isLoading;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F1419),
      appBar: AppBar(
        title: const Text('利用規約・プライバシーポリシー'),
        backgroundColor: const Color(0xFF1A202C),
        foregroundColor: Colors.white,
        automaticallyImplyLeading: widget.isViewOnlyMode, // 閲覧専用モードの場合は戻るボタンを表示
        bottom: _isLoading
            ? null
            : TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: '利用規約'),
                  Tab(text: 'プライバシーポリシー'),
                ],
                indicatorColor: Colors.indigoAccent,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.grey,
              ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.indigoAccent),
            SizedBox(height: 16),
            Text('利用規約を読み込み中...', style: TextStyle(color: Colors.white)),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, color: Colors.red, size: 48),
            SizedBox(height: 16),
            Text(
              _errorMessage!,
              style: TextStyle(color: Colors.red, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 16),
            ElevatedButton(onPressed: _loadTermsAndPrivacy, child: Text('再試行')),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [_buildTermsTab(), _buildPrivacyTab()],
          ),
        ),
        _buildBottomActions(),
      ],
    );
  }

  Widget _buildTermsTab() {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          if (!_termsScrolledToEnd)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.orange, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '最後までスクロールして内容をご確認ください',
                      style: TextStyle(color: Colors.orange, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              controller: _termsScrollController,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A202C),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '利用規約',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 16),
                    Text(
                      _termsContent ?? 'データを読み込み中...',
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                    SizedBox(height: 200), // スクロール用の余白
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyTab() {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          if (!_privacyScrolledToEnd)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.orange, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '最後までスクロールして内容をご確認ください',
                      style: TextStyle(color: Colors.orange, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              controller: _privacyScrollController,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A202C),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'プライバシーポリシー',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 16),
                    Text(
                      _privacyContent ?? 'データを読み込み中...',
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                    SizedBox(height: 200), // スクロール用の余白
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions() {
    // 閲覧専用モードの場合は「閉じる」ボタンのみ表示
    if (widget.isViewOnlyMode) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: Color(0xFF1A202C),
          border: Border(top: BorderSide(color: Colors.grey, width: 0.3)),
        ),
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4A5568),
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('閉じる', style: TextStyle(fontSize: 16)),
          ),
        ),
      );
    }

    // 初回ログイン時の場合は従来の「同意する/同意しない」ボタンを表示
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Color(0xFF1A202C),
        border: Border(top: BorderSide(color: Colors.grey, width: 0.3)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!canAgree && !_isLoading)
            const Text(
              '両方のタブの内容を最後まで確認してください',
              style: TextStyle(color: Colors.orange, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isLoading ? null : widget.onDecline,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text(
                    '同意しない',
                    style: TextStyle(color: Colors.red, fontSize: 16),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton(
                  onPressed: canAgree ? widget.onAgree : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canAgree
                        ? Colors.indigoAccent
                        : Colors.grey,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('同意する', style: TextStyle(fontSize: 16)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// 4. 管理者ダッシュボードの更新版

class AdminDashboardPage extends StatefulWidget {
  final User currentUser;

  const AdminDashboardPage({Key? key, required this.currentUser})
    : super(key: key);

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('管理者ダッシュボード'),
        backgroundColor: const Color(0xFF1A202C),
        foregroundColor: Colors.white,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: Colors.blue,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard), text: 'ダッシュボード'),
            Tab(icon: Icon(Icons.flag), text: '通報管理'),
            Tab(icon: Icon(Icons.comment_bank), text: '不適切コメント'),
            Tab(icon: Icon(Icons.block), text: 'ブロックユーザー'),
            Tab(icon: Icon(Icons.text_fields), text: '不適切単語'),
            Tab(icon: Icon(Icons.settings), text: 'お知らせ送信'),
          ],
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          ),
        ),
        child: TabBarView(
          controller: _tabController,
          children: [
            // ダッシュボードタブ
            AdminDashboardTab(),
            // 通報管理タブ
            ReportManagementTab(adminUserId: widget.currentUser.firebaseUid),
            // 不適切コメント管理タブ
            BlockedWordsTab(),
            // ブロックユーザー管理タブ
            BlockedUsersTab(),
            // 不適切単語管理タブ（新しく統合）
            InappropriateWordsTab(adminUserId: widget.currentUser.firebaseUid),

            NotificationSendTab(adminUserId: widget.currentUser.firebaseUid),
            // 設定タブ
          ],
        ),
      ),
    );
  }
}

// 3. ダッシュボード概要タブ
class AdminDashboardTab extends StatefulWidget {
  @override
  _AdminDashboardTabState createState() => _AdminDashboardTabState();
}

class _AdminDashboardTabState extends State<AdminDashboardTab> {
  Map<String, int> stats = {};
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    if (!mounted) return;
    setState(() => isLoading = true);

    try {
      final results = await Future.wait([
        _getReportsCount(),
        _getBlockedUsersCount(),
        _getBlockedWordsCount(),
        _getTotalUsersCount(),
        _getTotalPostsCount(),
      ]);
      if (!mounted) return;

      setState(() {
        // _getReportsCount()がMapを返す場合の処理
        final reportsData = results[0];
        stats = {
          'pendingReports': (reportsData is Map)
              ? (reportsData['pending'] ?? 0)
              : 0,
          'totalReports': (reportsData is Map)
              ? (reportsData['total'] ?? 0)
              : 0,
          'blockedUsers': results[1] as int,
          'blockedWords': results[2] as int,
          'totalUsers': results[3] as int,
          'totalPosts': results[4] as int,
        };
        isLoading = false;
      });
    } catch (e) {
      print('統計データ取得エラー: $e');
      setState(() => isLoading = false);
    }
  }

  Future<Map<String, int>> _getReportsCount() async {
    try {
      final pendingSnapshot = await FirebaseFirestore.instance
          .collection('reports')
          .where('status', isEqualTo: 'pending')
          .get();

      final totalSnapshot = await FirebaseFirestore.instance
          .collection('reports')
          .get();

      return {
        'pending': pendingSnapshot.docs.length,
        'total': totalSnapshot.docs.length,
      };
    } catch (e) {
      return {'pending': 0, 'total': 0};
    }
  }

  Future<int> _getBlockedUsersCount() async {
    try {
      int totalCount = 0;

      // 全ユーザーのblockedUsersサブコレクションをカウント
      final usersSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .get();

      for (final userDoc in usersSnapshot.docs) {
        final blockedUsersSnapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(userDoc.id)
            .collection('blockedUsers')
            .where('checked', isEqualTo: false) // deletedの代わりにchecked
            .get();

        totalCount += blockedUsersSnapshot.docs.length;
      }

      return totalCount;
    } catch (e) {
      print('ブロックユーザー数取得エラー: $e');
      return 0;
    }
  }

  Future<int> _getBlockedWordsCount() async {
    try {
      int totalCount = 0;

      // 全ユーザーのblockedWordsサブコレクションをカウント
      final usersSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .get();

      for (final userDoc in usersSnapshot.docs) {
        final blockedWordsSnapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(userDoc.id)
            .collection('blockedWords')
            .where('checked', isEqualTo: false) // deletedの代わりにchecked
            .get();

        totalCount += blockedWordsSnapshot.docs.length;
      }

      return totalCount;
    } catch (e) {
      print('ブロック単語数取得エラー: $e');
      return 0;
    }
  }

  Future<int> _getTotalUsersCount() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .get(); // deletedフィールドが存在しない場合は全て取得
      return snapshot.docs.length;
    } catch (e) {
      return 0;
    }
  }

  Future<int> _getTotalPostsCount() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('posts')
          .get();
      return snapshot.docs.length;
    } catch (e) {
      return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '管理者ダッシュボード',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),

          // 統計カード
          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              children: [
                _buildStatCard(
                  icon: Icons.flag,
                  title: '未処理通報',
                  value: stats['pendingReports']?.toString() ?? '0',
                  color: Colors.red,
                ),
                _buildStatCard(
                  icon: Icons.report,
                  title: '総通報数',
                  value: stats['totalReports']?.toString() ?? '0',
                  color: Colors.orange,
                ),
                _buildStatCard(
                  icon: Icons.block,
                  title: 'ブロックユーザー',
                  value: stats['blockedUsers']?.toString() ?? '0',
                  color: Colors.purple,
                ),
                _buildStatCard(
                  icon: Icons.text_fields,
                  title: 'ブロック単語',
                  value: stats['blockedWords']?.toString() ?? '0',
                  color: Colors.blue,
                ),
                _buildStatCard(
                  icon: Icons.people,
                  title: '総ユーザー数',
                  value: stats['totalUsers']?.toString() ?? '0',
                  color: Colors.green,
                ),
                _buildStatCard(
                  icon: Icons.post_add,
                  title: '総投稿数',
                  value: stats['totalPosts']?.toString() ?? '0',
                  color: Colors.teal,
                ),
              ],
            ),
          ),

          // 更新ボタン
          Center(
            child: ElevatedButton.icon(
              onPressed: _loadStats,
              icon: const Icon(Icons.refresh),
              label: const Text('更新'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4A5568),
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String title,
    required String value,
    required Color color,
  }) {
    return Card(
      color: const Color(0xFF2D3748),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// 4. ブロックユーザー管理タブ
class BlockedUsersTab extends StatefulWidget {
  @override
  _BlockedUsersTabState createState() => _BlockedUsersTabState();
}

// 修正版ブロックユーザータブ
class _BlockedUsersTabState extends State<BlockedUsersTab> {
  List<Map<String, dynamic>> blockedUsers = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadBlockedUsers();
  }

  Future<void> _loadBlockedUsers() async {
    setState(() => isLoading = true);
    final users = await AdminService.getAllBlockedUsers();
    setState(() {
      blockedUsers = users;
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ヘッダー
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Text(
                'ブロックユーザー管理',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: _loadBlockedUsers,
                child: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),

        // ブロックユーザー一覧
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : blockedUsers.isEmpty
              ? const Center(
                  child: Text(
                    'ブロックされているユーザーはありません',
                    style: TextStyle(color: Colors.white),
                  ),
                )
              : ListView.builder(
                  itemCount: blockedUsers.length,
                  itemBuilder: (context, index) {
                    final blockData = blockedUsers[index];
                    return _buildBlockedUserCard(blockData);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildBlockedUserCard(Map<String, dynamic> blockData) {
    return Card(
      color: const Color(0xFF2D3748),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: const Icon(Icons.block, color: Colors.red),
        title: Text(
          '${blockData['blockerUsername']} → ${blockData['blockedUsername']}',
          style: const TextStyle(color: Colors.white),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ブロック日時: ${blockData['blockedAt'] != null ? DateFormat('yyyy/MM/dd HH:mm').format(blockData['blockedAt'].toDate()) : '不明'}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            Text(
              '理由: ${blockData['reason']}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
        trailing: PopupMenuButton(
          color: const Color(0xFF4A5568),
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'details',
              child: Text('詳細を表示', style: TextStyle(color: Colors.white)),
            ),
          ],
          onSelected: (value) {
            if (value == 'details') {
              _showBlockDetails(blockData);
            }
          },
        ),
      ),
    );
  }

  void _showBlockDetails(Map<String, dynamic> blockData) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: const Text('ブロック詳細', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ブロックしたユーザー: ${blockData['blockerUsername']}',
              style: const TextStyle(color: Colors.white),
            ),
            Text(
              'ID: ${blockData['blockerUid']}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 16),
            Text(
              'ブロックされたユーザー: ${blockData['blockedUsername']}',
              style: const TextStyle(color: Colors.white),
            ),
            Text(
              'ID: ${blockData['blockedUid']}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 16),
            Text(
              'ブロック日時: ${blockData['blockedAt'] != null ? DateFormat('yyyy/MM/dd HH:mm:ss').format(blockData['blockedAt'].toDate()) : '不明'}',
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              '理由: ${blockData['reason']}',
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('閉じる'),
          ),
        ],
      ),
    );
  }
}

// 5. ブロック単語管理タブ
class BlockedWordsTab extends StatefulWidget {
  @override
  _BlockedWordsTabState createState() => _BlockedWordsTabState();
}

class _BlockedWordsTabState extends State<BlockedWordsTab> {
  List<Map<String, dynamic>> blockedWords = [];
  bool isLoading = true;
  Map<String, int> wordCounts = {};

  @override
  void initState() {
    super.initState();
    _loadBlockedWords();
  }

  Future<void> _loadBlockedWords() async {
    setState(() => isLoading = true);

    final words = await AdminService.getAllBlockedWords();

    // 単語の使用回数をカウント
    final counts = <String, int>{};
    for (final word in words) {
      final normalizedWord = word['normalizedWord'];
      counts[normalizedWord] = (counts[normalizedWord] ?? 0) + 1;
    }

    setState(() {
      blockedWords = words;
      wordCounts = counts;
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ヘッダー
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Text(
                'ブロック単語管理',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: _loadBlockedWords,
                child: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),

        // ブロック単語一覧
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : blockedWords.isEmpty
              ? const Center(
                  child: Text(
                    'ブロックされている単語はありません',
                    style: TextStyle(color: Colors.white),
                  ),
                )
              : ListView.builder(
                  itemCount: blockedWords.length,
                  itemBuilder: (context, index) {
                    final wordData = blockedWords[index];
                    return _buildBlockedWordCard(wordData);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildBlockedWordCard(Map<String, dynamic> wordData) {
    final count = wordCounts[wordData['normalizedWord']] ?? 1;

    return Card(
      color: const Color(0xFF2D3748),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: const Icon(Icons.text_fields, color: Colors.blue),
        title: Text(
          wordData['word'],
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ユーザー: ${wordData['username']}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            Text(
              'ブロック日時: ${wordData['blockedAt'] != null ? DateFormat('yyyy/MM/dd HH:mm').format(wordData['blockedAt'].toDate()) : '不明'}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
        trailing: count > 1
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.orange,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$count人',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

class AdCard extends StatefulWidget {
  const AdCard({super.key});

  @override
  State<AdCard> createState() => _AdCardState();
}

class _AdCardState extends State<AdCard> {
  NativeAd? _nativeAd;
  bool _isAdLoaded = false;

  @override
  void initState() {
    super.initState();

    _nativeAd = NativeAd(
      adUnitId: 'ca-app-pub-3940256099942544/2247696110', // テスト用
      factoryId: 'adFactoryExample', // ↓ Flutter 側に登録する必要あり
      request: const AdRequest(),
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          setState(() => _isAdLoaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          debugPrint('Native ad failed to load: $error');
        },
      ),
    );

    _nativeAd!.load();
  }

  @override
  void dispose() {
    _nativeAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAdLoaded) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A202C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.withOpacity(0.3)),
      ),
      child: AdWidget(ad: _nativeAd!),
      height: 150, // 必要に応じて調整
      alignment: Alignment.center,
    );
  }
}

// 1. 通報データモデル
// 1. 修正された通報データモデル
class Report {
  final String reportId;
  final String reportedPostId;
  final String reportedUserId;
  final String reporterUserId;
  final String? reportedCommentId;
  final String reason;
  final String status; // 'pending', 'resolved', 'dismissed'
  final Timestamp timestamp;
  final String? adminMessage;
  final String? adminUserId;
  final Timestamp? resolvedAt;
  final String? type; // 'post', 'comment' など
  final String? additionalInfo;
  final bool? resolved;

  Report({
    required this.reportId,
    required this.reportedPostId,
    required this.reportedUserId,
    required this.reporterUserId,
    required this.reason,
    this.reportedCommentId,
    this.status = 'pending',
    required this.timestamp,
    this.adminMessage,
    this.adminUserId,
    this.resolvedAt,
    this.type,
    this.additionalInfo,
    this.resolved,
  });

  factory Report.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;

    // デバッグ用ログ
    print('通報データをパース中: ${doc.id}');
    print('データ内容: $data');

    return Report(
      reportId: doc.id,
      // フィールド名の違いに対応
      reportedPostId: data['postId'] ?? data['reportedPostId'] ?? '',
      reportedUserId: data['targetId'] ?? data['reportedUserId'] ?? '',
      reporterUserId: data['reporterId'] ?? data['reporterUserId'] ?? '',
      reason: data['reason'] ?? 'other',
      status: data['status'] ?? 'pending',
      timestamp: data['timestamp'] ?? Timestamp.now(),
      adminMessage: data['adminMessage'],
      adminUserId: data['adminUserId'],
      resolvedAt: data['resolvedAt'],
      type: data['type'],
      additionalInfo: data['additionalInfo'],
      resolved: data['resolved'],
    );
  }

  // JSON変換用（デバッグに便利）
  Map<String, dynamic> toJson() {
    return {
      'reportId': reportId,
      'reportedPostId': reportedPostId,
      'reportedUserId': reportedUserId,
      'reporterUserId': reporterUserId,
      'reason': reason,
      'status': status,
      'timestamp': timestamp,
      'adminMessage': adminMessage,
      'adminUserId': adminUserId,
      'resolvedAt': resolvedAt,
      'type': type,
      'additionalInfo': additionalInfo,
      'resolved': resolved,
    };
  }
}

// 3. 通報管理タブウィジェット
class ReportManagementTab extends StatefulWidget {
  final String adminUserId;

  const ReportManagementTab({Key? key, required this.adminUserId})
    : super(key: key);

  @override
  State<ReportManagementTab> createState() => _ReportManagementTabState();
}

class _ReportManagementTabState extends State<ReportManagementTab> {
  List<Report> reports = [];
  bool isLoading = true;
  String selectedStatus = 'pending';

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    print('通報データ読み込み開始: status=$selectedStatus');
    setState(() => isLoading = true);

    try {
      final loadedReports = await AdminService.getReports(
        status: selectedStatus,
      );
      print('読み込み完了: ${loadedReports.length}件');

      // デバッグ用：各通報の詳細を出力
      for (int i = 0; i < loadedReports.length; i++) {
        print('通報 $i: ${loadedReports[i].toJson()}');
      }

      setState(() {
        reports = loadedReports;
        isLoading = false;
      });
    } catch (e) {
      print('通報読み込みエラー: $e');
      setState(() => isLoading = false);

      // エラーをユーザーに表示
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('通報の読み込みに失敗しました: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ステータスフィルター
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Text('ステータス: ', style: TextStyle(color: Colors.white)),
              DropdownButton<String>(
                value: selectedStatus,
                dropdownColor: const Color(0xFF2D3748),
                style: const TextStyle(color: Colors.white),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('全て')),
                  DropdownMenuItem(value: 'pending', child: Text('未処理')),
                  DropdownMenuItem(value: 'resolved', child: Text('処理済み')),
                  DropdownMenuItem(value: 'dismissed', child: Text('却下済み')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => selectedStatus = value);
                    _loadReports();
                  }
                },
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: _loadReports,
                child: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),

        // デバッグ情報表示
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'デバッグ: ${reports.length}件の通報を表示中',
            style: const TextStyle(color: Colors.yellow, fontSize: 12),
          ),
        ),

        // 通報一覧
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : reports.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '通報はありません (ステータス: $selectedStatus)',
                        style: const TextStyle(color: Colors.white),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () async {
                          // Firestoreの通報コレクションを直接確認
                          final snapshot = await FirebaseFirestore.instance
                              .collection('reports')
                              .get();
                          print('Firestore直接確認: ${snapshot.docs.length}件の通報');
                          for (var doc in snapshot.docs) {
                            print('通報ID: ${doc.id}, データ: ${doc.data()}');
                          }
                        },
                        child: const Text('Firestore直接確認'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: reports.length,
                  itemBuilder: (context, index) {
                    final report = reports[index];
                    return _buildReportCard(report);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildReportCard(Report report) {
    return Card(
      color: const Color(0xFF2D3748),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ヘッダー
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _getStatusColor(report.status),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _getStatusText(report.status),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                // 通報タイプを表示
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: report.type == 'comment'
                        ? Colors.blue
                        : Colors.purple,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    report.type == 'comment' ? 'コメント' : '投稿',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
                const Spacer(),
                Text(
                  DateFormat('MM/dd HH:mm').format(report.timestamp.toDate()),
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 通報理由
            Row(
              children: [
                const Icon(Icons.flag, color: Colors.red, size: 16),
                const SizedBox(width: 8),
                Text(
                  _getReasonText(report.reason),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 投稿IDとコメントID
            Text(
              '投稿ID: ${report.reportedPostId}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            if (report.reportedCommentId != null) ...[
              Text(
                'コメントID: ${report.reportedCommentId}',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],

            const SizedBox(height: 12),

            // アクションボタン（コメント用と投稿用を分ける）
            if (report.status == 'pending') ...[
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => report.type == 'comment'
                          ? _showCommentDetail(report)
                          : _showPostDetail(report),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                      ),
                      child: Text(
                        report.type == 'comment' ? 'コメントを確認' : '投稿を確認',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => report.type == 'comment'
                          ? _showDeleteCommentConfirmation(report)
                          : _showDeleteConfirmation(report),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                      child: const Text('削除'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _dismissReport(report),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey,
                      ),
                      child: const Text('却下'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              // 処理済みの場合の情報表示（既存と同じ）
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '処理日時: ${report.resolvedAt != null ? DateFormat('MM/dd HH:mm').format(report.resolvedAt!.toDate()) : '不明'}',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    if (report.adminMessage != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '管理者メッセージ: ${report.adminMessage}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // 4. コメント詳細表示メソッドを新規作成
  Future<void> _showCommentDetail(Report report) async {
    try {
      // コメント詳細を取得（AdminServiceに新しいメソッドが必要）
      final comment = await AdminService.getCommentDetails(
        report.reportedPostId,
        report.reportedCommentId!,
      );

      if (comment == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('コメントが見つかりません（既に削除されている可能性があります）')),
          );
        }
        return;
      }

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: const Color(0xFF2D3748),
            title: const Text('コメント詳細', style: TextStyle(color: Colors.white)),
            content: Container(
              width: double.maxFinite,
              constraints: const BoxConstraints(maxHeight: 400),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'コメント投稿者: ${comment.username ?? '不明'}',
                      style: const TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'コメント日時: ${comment.timestamp != null ? DateFormat('yyyy/MM/dd HH:mm').format(comment.timestamp!.toDate()) : '不明'}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '通報タイプ: コメント',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    if (report.additionalInfo != null &&
                        report.additionalInfo!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        '追加情報: ${report.additionalInfo}',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Text(
                      'コメント内容:',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A202C),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        comment.content ?? '内容なし',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('閉じる'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  _showDeleteCommentConfirmation(report);
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('削除'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      print('コメント詳細表示エラー: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('コメント詳細の取得に失敗しました: $e')));
      }
    }
  }

  // 5. コメント削除確認ダイアログを新規作成
  Future<void> _showDeleteCommentConfirmation(Report report) async {
    final TextEditingController messageController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: const Text('コメント削除', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'このコメントを削除し、投稿者に通知を送信しますか？',
              style: TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 16),
            const Text(
              '削除理由（投稿者に送信されます）:',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: messageController,
              maxLines: 3,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: '例: 利用規約に違反するコメントのため削除いたします。',
                hintStyle: const TextStyle(color: Colors.grey),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                filled: true,
                fillColor: const Color(0xFF1A202C),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('削除'),
          ),
        ],
      ),
    );

    if (result == true && messageController.text.trim().isNotEmpty) {
      // コメント削除メソッドを呼び出し（AdminServiceに新しいメソッドが必要）
      final success = await AdminService.logicalDeleteCommentWithNotification(
        postId: report.reportedPostId,
        commentId: report.reportedCommentId!,
        userId: report.reportedUserId,
        adminUserId: widget.adminUserId,
        message: messageController.text.trim(),
        reportId: report.reportId,
      );

      if (success) {
        await _deleteReportFromFirestore(report.reportId);

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('コメントを削除し、ユーザーに通知を送信しました')),
        );
        _loadReports();
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('コメント削除に失敗しました')));
      }
    }
  }

  // 投稿詳細を表示
  Future<void> _showPostDetail(Report report) async {
    try {
      final post = await AdminService.getPostDetails(report.reportedPostId);
      if (post == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('投稿が見つかりません（既に削除されている可能性があります）')),
          );
        }
        return;
      }

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: const Color(0xFF2D3748),
            title: const Text('投稿詳細', style: TextStyle(color: Colors.white)),
            content: Container(
              width: double.maxFinite,
              constraints: const BoxConstraints(maxHeight: 400),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '投稿者: ${post.username ?? '不明'}',
                      style: const TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '投稿日時: ${post.timestamp != null ? DateFormat('yyyy/MM/dd HH:mm').format(post.timestamp!.toDate()) : '不明'}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '通報タイプ: ${report.type ?? '不明'}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    if (report.additionalInfo != null &&
                        report.additionalInfo!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        '追加情報: ${report.additionalInfo}',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Text(
                      '投稿内容:',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A202C),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        post.content ?? '内容なし',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('閉じる'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  _showDeleteConfirmation(report);
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('削除'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      print('投稿詳細表示エラー: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('投稿詳細の取得に失敗しました: $e')));
      }
    }
  }

  // 削除確認ダイアログ
  Future<void> _showDeleteConfirmation(Report report) async {
    final TextEditingController messageController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: const Text('投稿削除', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'この投稿を削除し、投稿者に通知を送信しますか？',
              style: TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 16),
            const Text(
              '削除理由（投稿者に送信されます）:',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: messageController,
              maxLines: 3,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: '例: 利用規約に違反する内容のため削除いたします。',
                hintStyle: const TextStyle(color: Colors.grey),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                filled: true,
                fillColor: const Color(0xFF1A202C),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('削除'),
          ),
        ],
      ),
    );

    if (result == true && messageController.text.trim().isNotEmpty) {
      final success = await AdminService.logicalDeletePostWithNotification(
        postId: report.reportedPostId,
        userId: report.reportedUserId,
        adminUserId: widget.adminUserId,
        message: messageController.text.trim(),
        reportId: report.reportId,
      );
      if (success) {
        await _deleteReportFromFirestore(report.reportId);

        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('投稿を削除し、ユーザーに通知を送信しました')));
        _loadReports();
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('削除に失敗しました')));
      }
    }
  }

  // 通報を却下
  Future<void> _dismissReport(Report report) async {
    final success = await AdminService.dismissReport(
      reportId: report.reportId,
      adminUserId: widget.adminUserId,
    );

    if (success) {
      await _deleteReportFromFirestore(report.reportId);

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('通報を却下しました')));
      _loadReports();
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('却下に失敗しました')));
    }
  }

  // Firestoreからreportを削除する関数
  Future<void> _deleteReportFromFirestore(String reportId) async {
    try {
      await FirebaseFirestore.instance
          .collection('reports')
          .doc(reportId)
          .delete();

      print('Report $reportId deleted from Firestore');
    } catch (e) {
      print('Error deleting report from Firestore: $e');
      throw e; // エラーを再スローして上位で処理
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'resolved':
        return Colors.green;
      case 'dismissed':
        return Colors.grey;
      case 'auto_processed':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  // 4. _ReportManagementTabStateの_getStatusTextメソッドを更新
  String _getStatusText(String status) {
    switch (status) {
      case 'pending':
        return '未処理';
      case 'resolved':
        return '処理済み';
      case 'dismissed':
        return '却下済み';
      case 'auto_processed':
        return '自動処理済み';
      default:
        return '不明';
    }
  }

  // 通報理由のテキスト変換を修正
  String _getReasonText(String reason) {
    const reasonMap = {
      'spam': 'スパム・迷惑行為',
      'harassment': 'ハラスメント・いじめ',
      'hate_speech': 'ヘイトスピーチ',
      'violence': '暴力的なコンテンツ',
      'sexual_content': '性的なコンテンツ',
      'false_information': '虚偽情報・誤解を招く内容',
      'copyright': '著作権侵害',
      'privacy': 'プライバシー侵害',
      'other': 'その他',
      // 新しい理由があれば追加
    };
    return reasonMap[reason] ?? '不明な理由 ($reason)';
  }
}

// 3. 🔥 新規: バッチフィルタリング用の拡張メソッド（AuthServiceに追加することを想定）
extension BlockedWordsFiltering on AuthService {
  /// より効率的なバッチフィルタリング処理
  Future<List<Post>> batchFilterPostsByBlockedWordsOptimized(
    String userUid,
    List<Post> posts,
  ) async {
    if (posts.isEmpty) return posts;

    try {
      // ブロック単語を取得（キャッシュ可能）
      final blockedWordsData = await getBlockedWordsList(userUid);
      final blockedWords = blockedWordsData
          .map((data) => data['normalized_word'] as String)
          .toList();

      if (blockedWords.isEmpty) return posts;

      // 並行処理でフィルタリング
      final futures = posts.map((post) async {
        return await _containsBlockedWord(post.content, blockedWords)
            ? null
            : post;
      }).toList();

      final results = await Future.wait(futures);
      return results.whereType<Post>().toList();
    } catch (e) {
      print('バッチフィルタリングエラー: $e');
      return posts; // エラー時は元の投稿をそのまま返す
    }
  }

  /// ブロック単語チェック用のヘルパー関数
  Future<bool> _containsBlockedWord(
    String content,
    List<String> blockedWords,
  ) async {
    final normalizedContent = content.toLowerCase().replaceAll(
      RegExp(r'\s+'),
      '',
    );

    for (final blockedWord in blockedWords) {
      if (normalizedContent.contains(blockedWord.toLowerCase())) {
        return true;
      }
    }
    return false;
  }
}

// 論理削除コンテンツ管理タブウィジェット
class DeletedContentTab extends StatefulWidget {
  final String adminUserId;

  const DeletedContentTab({Key? key, required this.adminUserId})
    : super(key: key);

  @override
  State<DeletedContentTab> createState() => _DeletedContentTabState();
}

class _DeletedContentTabState extends State<DeletedContentTab> {
  List<DeletedPost> deletedPosts = [];
  List<DeletedComment> deletedComments = [];
  bool isLoading = true;
  String selectedTab = 'posts'; // 'posts' または 'comments'
  Set<String> selectedPostIds = {};
  Set<String> selectedCommentIds = {};
  bool selectAllPosts = false;
  bool selectAllComments = false;

  @override
  void initState() {
    super.initState();
    _loadDeletedContent();
  }

  Future<void> _loadDeletedContent() async {
    print('論理削除コンテンツ読み込み開始');
    setState(() => isLoading = true);

    try {
      // 論理削除された投稿とコメントを並行で取得
      final results = await Future.wait([
        AdminService.getDeletedPosts(),
        AdminService.getDeletedComments(),
      ]);

      final loadedPosts = results[0] as List<DeletedPost>;
      final loadedComments = results[1] as List<DeletedComment>;

      print('読み込み完了: 投稿${loadedPosts.length}件, コメント${loadedComments.length}件');

      setState(() {
        deletedPosts = loadedPosts;
        deletedComments = loadedComments;
        isLoading = false;
        selectedPostIds.clear();
        selectedCommentIds.clear();
        selectAllPosts = false;
        selectAllComments = false;
      });
    } catch (e) {
      print('論理削除コンテンツ読み込みエラー: $e');
      setState(() => isLoading = false);

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('データの読み込みに失敗しました: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ヘッダー部分
        Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // タブ選択
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => setState(() => selectedTab = 'posts'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: selectedTab == 'posts'
                            ? Colors.blue
                            : const Color(0xFF2D3748),
                      ),
                      child: Text('削除済み投稿 (${deletedPosts.length})'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => setState(() => selectedTab = 'comments'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: selectedTab == 'comments'
                            ? Colors.blue
                            : const Color(0xFF2D3748),
                      ),
                      child: Text('削除済みコメント (${deletedComments.length})'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 操作ボタン
              Row(
                children: [
                  // 全選択/全解除ボタン
                  ElevatedButton(
                    onPressed: _toggleSelectAll,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                    ),
                    child: Text(
                      selectedTab == 'posts'
                          ? (selectAllPosts ? '全解除' : '全選択')
                          : (selectAllComments ? '全解除' : '全選択'),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // 選択削除ボタン
                  ElevatedButton(
                    onPressed: _hasSelectedItems()
                        ? _showDeleteSelectedConfirmation
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      disabledBackgroundColor: Colors.grey,
                    ),
                    child: Text('選択削除 (${_getSelectedCount()})'),
                  ),
                  const SizedBox(width: 8),

                  // 一括削除ボタン
                  ElevatedButton(
                    onPressed: _hasContentToDelete()
                        ? _showDeleteAllConfirmation
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red[800],
                      disabledBackgroundColor: Colors.grey,
                    ),
                    child: const Text('一括削除'),
                  ),
                  const Spacer(),

                  // リフレッシュボタン
                  ElevatedButton(
                    onPressed: _loadDeletedContent,
                    child: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ],
          ),
        ),

        // コンテンツ表示部分
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : selectedTab == 'posts'
              ? _buildPostsList()
              : _buildCommentsList(),
        ),
      ],
    );
  }

  Widget _buildPostsList() {
    if (deletedPosts.isEmpty) {
      return const Center(
        child: Text('論理削除された投稿はありません', style: TextStyle(color: Colors.white)),
      );
    }

    return ListView.builder(
      itemCount: deletedPosts.length,
      itemBuilder: (context, index) {
        final post = deletedPosts[index];
        final isSelected = selectedPostIds.contains(post.postId);

        return Card(
          color: isSelected ? const Color(0xFF4A5568) : const Color(0xFF2D3748),
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ヘッダー
                Row(
                  children: [
                    Checkbox(
                      value: isSelected,
                      onChanged: (value) => _togglePostSelection(post.postId),
                      activeColor: Colors.blue,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '投稿者: ${post.username ?? '不明'}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '削除日時: ${post.deletedAt != null ? DateFormat('yyyy/MM/dd HH:mm').format(post.deletedAt!.toDate()) : '不明'}',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => _showPostDetail(post),
                      icon: const Icon(Icons.visibility, color: Colors.blue),
                    ),
                    IconButton(
                      onPressed: () => _showDeleteSinglePostConfirmation(post),
                      icon: const Icon(Icons.delete_forever, color: Colors.red),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // 投稿内容プレビュー
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A202C),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    post.content!.length > 100
                        ? '${post.content!.substring(0, 100)}...'
                        : post.content ?? '内容なし',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),

                // 削除理由
                if (post.deletionReason != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '削除理由: ${post.deletionReason}',
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCommentsList() {
    if (deletedComments.isEmpty) {
      return const Center(
        child: Text('論理削除されたコメントはありません', style: TextStyle(color: Colors.white)),
      );
    }

    return ListView.builder(
      itemCount: deletedComments.length,
      itemBuilder: (context, index) {
        final comment = deletedComments[index];
        final isSelected = selectedCommentIds.contains(comment.commentId);

        return Card(
          color: isSelected ? const Color(0xFF4A5568) : const Color(0xFF2D3748),
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ヘッダー
                Row(
                  children: [
                    Checkbox(
                      value: isSelected,
                      onChanged: (value) =>
                          _toggleCommentSelection(comment.commentId),
                      activeColor: Colors.blue,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'コメント投稿者: ${comment.username ?? '不明'}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '削除日時: ${comment.deletedAt != null ? DateFormat('yyyy/MM/dd HH:mm').format(comment.deletedAt!.toDate()) : '不明'}',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            '投稿ID: ${comment.postId}',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => _showCommentDetail(comment),
                      icon: const Icon(Icons.visibility, color: Colors.blue),
                    ),
                    IconButton(
                      onPressed: () =>
                          _showDeleteSingleCommentConfirmation(comment),
                      icon: const Icon(Icons.delete_forever, color: Colors.red),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // コメント内容プレビュー
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A202C),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    comment.content!.length > 100
                        ? '${comment.content!.substring(0, 100)}...'
                        : comment.content ?? '内容なし',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),

                // 削除理由
                if (comment.deletionReason != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '削除理由: ${comment.deletionReason}',
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  // 選択関連のメソッド
  void _toggleSelectAll() {
    setState(() {
      if (selectedTab == 'posts') {
        selectAllPosts = !selectAllPosts;
        if (selectAllPosts) {
          selectedPostIds = deletedPosts.map((p) => p.postId).toSet();
        } else {
          selectedPostIds.clear();
        }
      } else {
        selectAllComments = !selectAllComments;
        if (selectAllComments) {
          selectedCommentIds = deletedComments.map((c) => c.commentId).toSet();
        } else {
          selectedCommentIds.clear();
        }
      }
    });
  }

  void _togglePostSelection(String postId) {
    setState(() {
      if (selectedPostIds.contains(postId)) {
        selectedPostIds.remove(postId);
        selectAllPosts = false;
      } else {
        selectedPostIds.add(postId);
        selectAllPosts = selectedPostIds.length == deletedPosts.length;
      }
    });
  }

  void _toggleCommentSelection(String commentId) {
    setState(() {
      if (selectedCommentIds.contains(commentId)) {
        selectedCommentIds.remove(commentId);
        selectAllComments = false;
      } else {
        selectedCommentIds.add(commentId);
        selectAllComments = selectedCommentIds.length == deletedComments.length;
      }
    });
  }

  bool _hasSelectedItems() {
    return selectedTab == 'posts'
        ? selectedPostIds.isNotEmpty
        : selectedCommentIds.isNotEmpty;
  }

  bool _hasContentToDelete() {
    return selectedTab == 'posts'
        ? deletedPosts.isNotEmpty
        : deletedComments.isNotEmpty;
  }

  int _getSelectedCount() {
    return selectedTab == 'posts'
        ? selectedPostIds.length
        : selectedCommentIds.length;
  }

  // 詳細表示メソッド
  Future<void> _showPostDetail(DeletedPost post) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: const Text('削除済み投稿詳細', style: TextStyle(color: Colors.white)),
        content: Container(
          width: double.maxFinite,
          constraints: const BoxConstraints(maxHeight: 500),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDetailRow('投稿ID', post.postId),
                _buildDetailRow('投稿者', post.username ?? '不明'),
                _buildDetailRow(
                  '投稿日時',
                  post.timestamp != null
                      ? DateFormat(
                          'yyyy/MM/dd HH:mm',
                        ).format(post.timestamp!.toDate())
                      : '不明',
                ),
                _buildDetailRow(
                  '削除日時',
                  post.deletedAt != null
                      ? DateFormat(
                          'yyyy/MM/dd HH:mm',
                        ).format(post.deletedAt!.toDate())
                      : '不明',
                ),
                if (post.deletionReason != null)
                  _buildDetailRow('削除理由', post.deletionReason!),
                const SizedBox(height: 16),
                const Text(
                  '投稿内容:',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A202C),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    post.content ?? '内容なし',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('閉じる'),
          ),
        ],
      ),
    );
  }

  Future<void> _showCommentDetail(DeletedComment comment) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: const Text('削除済みコメント詳細', style: TextStyle(color: Colors.white)),
        content: Container(
          width: double.maxFinite,
          constraints: const BoxConstraints(maxHeight: 500),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDetailRow('コメントID', comment.commentId),
                _buildDetailRow('投稿ID', comment.postId),
                _buildDetailRow('コメント投稿者', comment.username ?? '不明'),
                _buildDetailRow(
                  'コメント日時',
                  comment.timestamp != null
                      ? DateFormat(
                          'yyyy/MM/dd HH:mm',
                        ).format(comment.timestamp!.toDate())
                      : '不明',
                ),
                _buildDetailRow(
                  '削除日時',
                  comment.deletedAt != null
                      ? DateFormat(
                          'yyyy/MM/dd HH:mm',
                        ).format(comment.deletedAt!.toDate())
                      : '不明',
                ),
                if (comment.deletionReason != null)
                  _buildDetailRow('削除理由', comment.deletionReason!),
                const SizedBox(height: 16),
                const Text(
                  'コメント内容:',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A202C),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    comment.content ?? '内容なし',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('閉じる'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: const TextStyle(
                color: Colors.grey,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // 削除確認ダイアログ
  Future<void> _showDeleteSelectedConfirmation() async {
    final count = _getSelectedCount();
    final type = selectedTab == 'posts' ? '投稿' : 'コメント';

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: Text('選択$type削除', style: const TextStyle(color: Colors.white)),
        content: Text(
          '選択された$count件の$typeを完全に削除しますか？\nこの操作は取り消せません。',
          style: const TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('削除'),
          ),
        ],
      ),
    );

    if (result == true) {
      await _deleteSelected();
    }
  }

  Future<void> _showDeleteAllConfirmation() async {
    final count = selectedTab == 'posts'
        ? deletedPosts.length
        : deletedComments.length;
    final type = selectedTab == 'posts' ? '投稿' : 'コメント';

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: Text('全$type削除', style: const TextStyle(color: Colors.white)),
        content: Text(
          '全ての削除済み$type（$count件）を完全に削除しますか？\nこの操作は取り消せません。',
          style: const TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red[800]),
            child: const Text('全削除'),
          ),
        ],
      ),
    );

    if (result == true) {
      await _deleteAll();
    }
  }

  Future<void> _showDeleteSinglePostConfirmation(DeletedPost post) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: const Text('投稿削除', style: TextStyle(color: Colors.white)),
        content: const Text(
          'この投稿を完全に削除しますか？\nこの操作は取り消せません。',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('削除'),
          ),
        ],
      ),
    );

    if (result == true) {
      await _deleteSinglePost(post.postId);
    }
  }

  Future<void> _showDeleteSingleCommentConfirmation(
    DeletedComment comment,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: const Text('コメント削除', style: TextStyle(color: Colors.white)),
        content: const Text(
          'このコメントを完全に削除しますか？\nこの操作は取り消せません。',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('削除'),
          ),
        ],
      ),
    );

    if (result == true) {
      await _deleteSingleComment(comment.commentId, comment.postId);
    }
  }

  // 削除実行メソッド
  Future<void> _deleteSelected() async {
    try {
      if (selectedTab == 'posts') {
        final success = await AdminService.permanentlyDeletePosts(
          selectedPostIds.toList(),
        );
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${selectedPostIds.length}件の投稿を削除しました')),
          );
        } else {
          throw Exception('削除に失敗しました');
        }
      } else {
        final success = await AdminService.permanentlyDeleteComments(
          selectedCommentIds.toList(),
        );
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${selectedCommentIds.length}件のコメントを削除しました'),
            ),
          );
        } else {
          throw Exception('削除に失敗しました');
        }
      }
      await _loadDeletedContent();
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('削除に失敗しました: $e')));
    }
  }

  Future<void> _deleteAll() async {
    try {
      if (selectedTab == 'posts') {
        final postIds = deletedPosts.map((p) => p.postId).toList();
        final success = await AdminService.permanentlyDeletePosts(postIds);
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${postIds.length}件の投稿を削除しました')),
          );
        } else {
          throw Exception('削除に失敗しました');
        }
      } else {
        final commentIds = deletedComments.map((c) => c.commentId).toList();
        final success = await AdminService.permanentlyDeleteComments(
          commentIds,
        );
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${commentIds.length}件のコメントを削除しました')),
          );
        } else {
          throw Exception('削除に失敗しました');
        }
      }
      await _loadDeletedContent();
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('削除に失敗しました: $e')));
    }
  }

  Future<void> _deleteSinglePost(String postId) async {
    try {
      final success = await AdminService.permanentlyDeletePosts([postId]);
      if (success) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('投稿を削除しました')));
        await _loadDeletedContent();
      } else {
        throw Exception('削除に失敗しました');
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('削除に失敗しました: $e')));
    }
  }

  Future<void> _deleteSingleComment(String commentId, String postId) async {
    try {
      final success = await AdminService.permanentlyDeleteComments([commentId]);
      if (success) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('コメントを削除しました')));
        await _loadDeletedContent();
      } else {
        throw Exception('削除に失敗しました');
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('削除に失敗しました: $e')));
    }
  }
}

// 論理削除された投稿モデル
class DeletedPost {
  final String postId;
  final String userId;
  final String? username;
  final String? content;
  final Timestamp? timestamp;
  final Timestamp? deletedAt;
  final String? deletedBy;
  final String? deletionReason;

  DeletedPost({
    required this.postId,
    required this.userId,
    this.username,
    this.content,
    this.timestamp,
    this.deletedAt,
    this.deletedBy,
    this.deletionReason,
  });

  factory DeletedPost.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;

    return DeletedPost(
      postId: doc.id,
      userId: data['userId'] ?? '',
      username: data['username'], // ユーザー名は別途取得が必要
      content: data['content'],
      timestamp: data['timestamp'],
      deletedAt: data['deletedAt'],
      deletedBy: data['deletedBy'],
      deletionReason: data['deleteReason'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'postId': postId,
      'userId': userId,
      'username': username,
      'content': content,
      'timestamp': timestamp,
      'deletedAt': deletedAt,
      'deletedBy': deletedBy,
      'deletionReason': deletionReason,
    };
  }
}

// 論理削除されたコメントモデル
class DeletedComment {
  final String commentId;
  final String postId;
  final String userId;
  final String? username;
  final String? content;
  final Timestamp? timestamp;
  final Timestamp? deletedAt;
  final String? deletedBy;
  final String? deletionReason;

  DeletedComment({
    required this.commentId,
    required this.postId,
    required this.userId,
    this.username,
    this.content,
    this.timestamp,
    this.deletedAt,
    this.deletedBy,
    this.deletionReason,
  });

  factory DeletedComment.fromFirestore(DocumentSnapshot doc, String postId) {
    final data = doc.data() as Map<String, dynamic>;

    return DeletedComment(
      commentId: doc.id,
      postId: postId,
      userId: data['userId'] ?? '',
      username: data['username'], // ユーザー名は別途取得が必要
      content: data['content'],
      timestamp: data['timestamp'],
      deletedAt: data['deletedAt'],
      deletedBy: data['deletedBy'],
      deletionReason: data['deleteReason'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'commentId': commentId,
      'postId': postId,
      'userId': userId,
      'username': username,
      'content': content,
      'timestamp': timestamp,
      'deletedAt': deletedAt,
      'deletedBy': deletedBy,
      'deletionReason': deletionReason,
    };
  }
}

// 1. 不適切単語管理サービス
class InappropriateWordsService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // 不適切単語をチェック
  static Future<List<String>> checkInappropriateWords(String text) async {
    try {
      final snapshot = await _firestore
          .collection('inappropriateWords')
          .where('active', isEqualTo: true)
          .get();

      List<String> foundWords = [];
      String normalizedText = _normalizeText(text);

      for (final doc in snapshot.docs) {
        final data = doc.data();
        String word = data['word'] ?? '';
        String normalizedWord = data['normalizedWord'] ?? word;

        if (normalizedText.contains(normalizedWord.toLowerCase())) {
          foundWords.add(word);
        }
      }

      return foundWords;
    } catch (e) {
      print('不適切単語チェックエラー: $e');
      return [];
    }
  }

  // テキストを正規化（ひらがな・カタカナ変換、記号除去など）
  static String _normalizeText(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\u3040-\u309F\u30A0-\u30FF\u4E00-\u9FAF]'), '')
        .replaceAll('ー', '')
        .replaceAll('っ', 'つ')
        .replaceAll('ゃ', 'や')
        .replaceAll('ゅ', 'ゆ')
        .replaceAll('ょ', 'よ');
  }

  // 不適切単語リストを取得
  static Future<List<Map<String, dynamic>>> getInappropriateWords() async {
    try {
      final snapshot = await _firestore
          .collection('inappropriateWords')
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'id': doc.id,
          'word': data['word'] ?? '',
          'normalizedWord': data['normalizedWord'] ?? '',
          'active': data['active'] ?? true,
          'createdAt': data['createdAt'],
          'createdBy': data['createdBy'] ?? '',
          'reason': data['reason'] ?? '',
        };
      }).toList();
    } catch (e) {
      print('不適切単語取得エラー: $e');
      return [];
    }
  }

  // 不適切単語を追加
  static Future<bool> addInappropriateWord({
    required String word,
    required String adminUserId,
    String reason = '',
  }) async {
    try {
      final normalizedWord = _normalizeText(word);

      // 重複チェック
      final existingSnapshot = await _firestore
          .collection('inappropriateWords')
          .where('normalizedWord', isEqualTo: normalizedWord)
          .get();

      if (existingSnapshot.docs.isNotEmpty) {
        return false; // 既に存在する
      }

      await _firestore.collection('inappropriateWords').add({
        'word': word,
        'normalizedWord': normalizedWord,
        'active': true,
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': adminUserId,
        'reason': reason,
      });

      return true;
    } catch (e) {
      print('不適切単語追加エラー: $e');
      return false;
    }
  }

  // 不適切単語を削除
  static Future<bool> removeInappropriateWord(String wordId) async {
    try {
      await _firestore.collection('inappropriateWords').doc(wordId).delete();
      return true;
    } catch (e) {
      print('不適切単語削除エラー: $e');
      return false;
    }
  }

  // 不適切単語の有効/無効を切り替え
  static Future<bool> toggleInappropriateWord(
    String wordId,
    bool active,
  ) async {
    try {
      await _firestore.collection('inappropriateWords').doc(wordId).update({
        'active': active,
      });
      return true;
    } catch (e) {
      print('不適切単語状態変更エラー: $e');
      return false;
    }
  }
}

// 1. 不適切単語チェック例外クラス
class InappropriateContentException implements Exception {
  final List<String> foundWords;
  final String message;

  InappropriateContentException(this.foundWords, this.message);

  @override
  String toString() => message;
}

// 不適切単語管理タブ（ダッシュボード用）
class InappropriateWordsTab extends StatefulWidget {
  final String adminUserId;

  const InappropriateWordsTab({Key? key, required this.adminUserId})
    : super(key: key);

  @override
  _InappropriateWordsTabState createState() => _InappropriateWordsTabState();
}

class _InappropriateWordsTabState extends State<InappropriateWordsTab> {
  List<Map<String, dynamic>> inappropriateWords = [];
  bool loading = true;
  final TextEditingController _wordController = TextEditingController();
  final TextEditingController _reasonController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadInappropriateWords();
  }

  Future<void> _loadInappropriateWords() async {
    setState(() => loading = true);
    try {
      final words = await InappropriateWordsService.getInappropriateWords();
      setState(() {
        inappropriateWords = words;
        loading = false;
      });
    } catch (e) {
      print('不適切単語取得エラー: $e');
      setState(() => loading = false);
    }
  }

  Future<void> _addWord() async {
    final word = _wordController.text.trim();
    final reason = _reasonController.text.trim();

    if (word.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('単語を入力してください'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final success = await InappropriateWordsService.addInappropriateWord(
      word: word,
      adminUserId: widget.adminUserId,
      reason: reason,
    );

    if (success) {
      _wordController.clear();
      _reasonController.clear();
      _loadInappropriateWords();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('不適切単語を追加しました'),
          backgroundColor: Colors.green,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('追加に失敗しました（重複している可能性があります）'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _removeWord(String wordId) async {
    final success = await InappropriateWordsService.removeInappropriateWord(
      wordId,
    );
    if (success) {
      _loadInappropriateWords();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('不適切単語を削除しました'),
          backgroundColor: Colors.green,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('削除に失敗しました'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _toggleWord(String wordId, bool currentActive) async {
    final success = await InappropriateWordsService.toggleInappropriateWord(
      wordId,
      !currentActive,
    );
    if (success) {
      _loadInappropriateWords();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(currentActive ? '単語を無効化しました' : '単語を有効化しました'),
          backgroundColor: Colors.blue,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
        ),
      ),
      child: Column(
        children: [
          // ヘッダー部分
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.text_fields, color: Colors.white, size: 24),
                const SizedBox(width: 8),
                const Text(
                  '不適切単語管理',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  onPressed: _loadInappropriateWords,
                ),
              ],
            ),
          ),

          // 単語追加フォーム
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF2D3748),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '新しい不適切単語を追加',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _wordController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: '不適切単語',
                    labelStyle: const TextStyle(color: Colors.grey),
                    hintText: '追加する単語を入力',
                    hintStyle: const TextStyle(color: Colors.grey),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Colors.grey),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Colors.blue),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _reasonController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: '理由（任意）',
                    labelStyle: const TextStyle(color: Colors.grey),
                    hintText: '追加理由を入力',
                    hintStyle: const TextStyle(color: Colors.grey),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Colors.grey),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Colors.blue),
                    ),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _addWord,
                    icon: const Icon(Icons.add),
                    label: const Text('単語を追加'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 統計情報
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF374151),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                _buildStatItem(
                  '総単語数',
                  inappropriateWords.length.toString(),
                  Icons.text_fields,
                  Colors.blue,
                ),
                const SizedBox(width: 16),
                _buildStatItem(
                  '有効単語',
                  inappropriateWords
                      .where((w) => w['active'] == true)
                      .length
                      .toString(),
                  Icons.check_circle,
                  Colors.green,
                ),
                const SizedBox(width: 16),
                _buildStatItem(
                  '無効単語',
                  inappropriateWords
                      .where((w) => w['active'] == false)
                      .length
                      .toString(),
                  Icons.cancel,
                  Colors.red,
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 単語リスト
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF2D3748),
                borderRadius: BorderRadius.circular(12),
              ),
              child: loading
                  ? const Center(
                      child: CircularProgressIndicator(color: Colors.blue),
                    )
                  : inappropriateWords.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.text_fields_outlined,
                            size: 64,
                            color: Colors.grey,
                          ),
                          SizedBox(height: 16),
                          Text(
                            '不適切単語が登録されていません',
                            style: TextStyle(color: Colors.grey, fontSize: 16),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: inappropriateWords.length,
                      itemBuilder: (context, index) {
                        final word = inappropriateWords[index];
                        final isActive = word['active'] ?? true;

                        return Card(
                          color: const Color(0xFF374151),
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: ListTile(
                            leading: Icon(
                              isActive
                                  ? Icons.text_fields
                                  : Icons.text_fields_outlined,
                              color: isActive ? Colors.blue : Colors.grey,
                            ),
                            title: Text(
                              word['word'] ?? '',
                              style: TextStyle(
                                color: isActive ? Colors.white : Colors.grey,
                                decoration: isActive
                                    ? TextDecoration.none
                                    : TextDecoration.lineThrough,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: word['reason']?.isNotEmpty == true
                                ? Text(
                                    '理由: ${word['reason']}',
                                    style: const TextStyle(color: Colors.grey),
                                  )
                                : null,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // アクティブ/非アクティブ切り替えスイッチ
                                Switch(
                                  value: isActive,
                                  onChanged: (value) =>
                                      _toggleWord(word['id'], isActive),
                                  activeColor: Colors.green,
                                  inactiveTrackColor: Colors.grey,
                                ),
                                const SizedBox(width: 8),
                                // 削除ボタン
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.red,
                                  ),
                                  onPressed: () => _showDeleteDialog(
                                    word['id'],
                                    word['word'],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildStatItem(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        ],
      ),
    );
  }

  void _showDeleteDialog(String wordId, String word) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text(
          '削除確認',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Text(
          '「$word」を削除しますか？\nこの操作は取り消せません。',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _removeWord(wordId);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('削除'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _wordController.dispose();
    _reasonController.dispose();
    super.dispose();
  }
}

// 4. 通知送信タブウィジェット
class NotificationSendTab extends StatefulWidget {
  final String adminUserId;

  const NotificationSendTab({Key? key, required this.adminUserId})
    : super(key: key);

  @override
  State<NotificationSendTab> createState() => _NotificationSendTabState();
}

class _NotificationSendTabState extends State<NotificationSendTab> {
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  String _targetType = 'all';
  bool _isImportant = false;
  List<String> _selectedUserIds = [];
  List<Map<String, dynamic>> _allUsers = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    final users = await AdminService.getAllUsers();
    setState(() {
      _allUsers = users;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // タイトル入力
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'タイトル',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _titleController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: '通知のタイトルを入力',
                      hintStyle: TextStyle(color: Colors.grey[400]),
                      filled: true,
                      fillColor: const Color(0xFF1E293B),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 内容入力
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '内容',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _contentController,
                    style: const TextStyle(color: Colors.white),
                    maxLines: 5,
                    decoration: InputDecoration(
                      hintText: '通知の内容を入力',
                      hintStyle: TextStyle(color: Colors.grey[400]),
                      filled: true,
                      fillColor: const Color(0xFF1E293B),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 送信対象選択
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '送信対象',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: RadioListTile<String>(
                          title: const Text(
                            '全ユーザー',
                            style: TextStyle(color: Colors.white),
                          ),
                          value: 'all',
                          groupValue: _targetType,
                          onChanged: (value) {
                            setState(() {
                              _targetType = value!;
                              _selectedUserIds.clear();
                            });
                          },
                          activeColor: Colors.blue,
                        ),
                      ),
                      Expanded(
                        child: RadioListTile<String>(
                          title: const Text(
                            '特定ユーザー',
                            style: TextStyle(color: Colors.white),
                          ),
                          value: 'specific',
                          groupValue: _targetType,
                          onChanged: (value) {
                            setState(() {
                              _targetType = value!;
                            });
                          },
                          activeColor: Colors.blue,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 特定ユーザー選択（条件付き表示）
            if (_targetType == 'specific') ...[
              const SizedBox(height: 16),
              _buildCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '対象ユーザー選択 (${_selectedUserIds.length}人選択中)',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      height: 200,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: ListView.builder(
                        itemCount: _allUsers.length,
                        itemBuilder: (context, index) {
                          final user = _allUsers[index];
                          final isSelected = _selectedUserIds.contains(
                            user['uid'],
                          );

                          return CheckboxListTile(
                            title: Text(
                              user['username'],
                              style: const TextStyle(color: Colors.white),
                            ),
                            subtitle: Text(
                              user['email'],
                              style: TextStyle(color: Colors.grey[400]),
                            ),
                            value: isSelected,
                            onChanged: (bool? value) {
                              setState(() {
                                if (value == true) {
                                  _selectedUserIds.add(user['uid']);
                                } else {
                                  _selectedUserIds.remove(user['uid']);
                                }
                              });
                            },
                            activeColor: Colors.blue,
                            checkColor: Colors.white,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),

            // 重要度設定
            _buildCard(
              child: SwitchListTile(
                title: const Text(
                  '重要な通知',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: const Text(
                  'アプリ起動時に表示されます',
                  style: TextStyle(color: Colors.grey),
                ),
                value: _isImportant,
                onChanged: (bool value) {
                  setState(() {
                    _isImportant = value;
                  });
                },
                activeColor: Colors.orange,
              ),
            ),

            const SizedBox(height: 24),

            // 送信ボタン
            ElevatedButton(
              onPressed: _isLoading ? null : _sendNotification,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: _isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text(
                      '通知を送信',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[700]!),
      ),
      child: child,
    );
  }

  Future<void> _sendNotification() async {
    if (_titleController.text.trim().isEmpty) {
      _showErrorDialog('タイトルを入力してください');
      return;
    }

    if (_contentController.text.trim().isEmpty) {
      _showErrorDialog('内容を入力してください');
      return;
    }

    if (_targetType == 'specific' && _selectedUserIds.isEmpty) {
      _showErrorDialog('送信対象のユーザーを選択してください');
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final success = await AdminService.sendNotification(
        title: _titleController.text.trim(),
        content: _contentController.text.trim(),
        adminUserId: widget.adminUserId,
        isImportant: _isImportant,
        targetType: _targetType,
        targetUserIds: _targetType == 'specific' ? _selectedUserIds : null,
      );

      if (success) {
        _showSuccessDialog();
        _clearForm();
      } else {
        _showErrorDialog('通知の送信に失敗しました');
      }
    } catch (e) {
      _showErrorDialog('エラーが発生しました: $e');
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _clearForm() {
    _titleController.clear();
    _contentController.clear();
    setState(() {
      _targetType = 'all';
      _isImportant = false;
      _selectedUserIds.clear();
    });
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: const Text('成功', style: TextStyle(color: Colors.green)),
        content: const Text('通知を送信しました', style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2D3748),
        title: const Text('エラー', style: TextStyle(color: Colors.red)),
        content: Text(message, style: const TextStyle(color: Colors.white)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }
}

// 6. 重要通知ダイアログ（アプリ起動時用）
class ImportantNotificationDialog extends StatelessWidget {
  final List<AppNotificationall> notifications;
  final String userId;
  final VoidCallback onAllRead;

  const ImportantNotificationDialog({
    Key? key,
    required this.notifications,
    required this.userId,
    required this.onAllRead,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF2D3748),
      title: const Row(
        children: [
          Icon(Icons.priority_high, color: Colors.orange),
          SizedBox(width: 8),
          Text('重要なお知らせ', style: TextStyle(color: Colors.white)),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: notifications.length,
          itemBuilder: (context, index) {
            final notification = notifications[index];
            return Card(
              color: const Color(0xFF1E293B),
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notification.content,
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '送信者: ${notification.adminUsername}',
                      style: const TextStyle(color: Colors.grey, fontSize: 10),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            // すべての重要通知を既読にする処理
            for (final notification in notifications) {
              await NotificationServiceglobal.markAsRead(
                userId,
                notification.id,
                notification.targetType,
              );
            }
            onAllRead(); // コールバック実行
          },
          child: const Text('全て確認済み', style: TextStyle(color: Colors.blue)),
        ),
        TextButton(
          onPressed: () {
            Navigator.pop(context); // ダイアログを閉じる（既読にはしない）
          },
          child: const Text('後で確認', style: TextStyle(color: Colors.grey)),
        ),
      ],
    );
  }
}
