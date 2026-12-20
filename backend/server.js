const express = require('express');
const cors = require('cors');
const sqlite3 = require('sqlite3').verbose();
const path = require('path');
const router = express.Router();
const app = express();
const PORT = 3001;

// データベース設定
const db = new sqlite3.Database(':memory:'); // 本番環境では永続化されたDBを使用

// ミドルウェア
app.use(cors());
app.use(express.json());

// データベース初期化
db.serialize(() => {
  // ユーザーテーブル
  db.run(`
  CREATE TABLE users (
    user_id INTEGER PRIMARY KEY AUTOINCREMENT,
    firebase_uid TEXT UNIQUE, 
    anonymous_id TEXT UNIQUE,
    username TEXT NOT NULL,
    email TEXT,
    photo_url TEXT, 
    bio TEXT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP
  )
`);

  // 投稿テーブル
  db.run(`
    CREATE TABLE posts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      firebase_uid STRING,
      content TEXT NOT NULL,
      is_truth INTEGER NOT NULL,
      category TEXT NOT NULL,
      created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
      FOREIGN KEY (firebase_uid) REFERENCES users (firebase_uid)
    )
  `);

  // 投票テーブル
  db.run(`
    CREATE TABLE votes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      post_id INTEGER,
      firebase_uid STRING,
      vote_type TEXT NOT NULL,
      created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
      FOREIGN KEY (post_id) REFERENCES posts (id),
      FOREIGN KEY (firebase_uid) REFERENCES users (firebase_uid),
      UNIQUE(post_id, firebase_uid)
    )
  `);

  // いいねテーブル
  db.run(`
    CREATE TABLE likes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      post_id INTEGER,
      firebase_uid STRING,
      created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
      FOREIGN KEY (post_id) REFERENCES posts (id),
      FOREIGN KEY (firebase_uid) REFERENCES users (firebase_uid),
      UNIQUE(post_id, firebase_uid)
    )
  `);

  // シェアテーブル
  db.run(`
    CREATE TABLE shares (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      post_id INTEGER,
      firebase_uid STRING,
      created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
      FOREIGN KEY (post_id) REFERENCES posts (id),
      FOREIGN KEY (firebase_uid) REFERENCES users (firebase_uid)
    )
  `);

  // コメントテーブル
  db.run(`
    CREATE TABLE comments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      post_id INTEGER,
      firebase_uid STRING,
      content TEXT NOT NULL,
      created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
      FOREIGN KEY (post_id) REFERENCES posts (id),
      FOREIGN KEY (firebase_uid) REFERENCES users (firebase_uid)
    )
  `);

  // 公開状態テーブル
  db.run(`
    CREATE TABLE post_reveals (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      post_id INTEGER,
      firebase_uid STRING,
      created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
      FOREIGN KEY (post_id) REFERENCES posts (id),
      FOREIGN KEY (firebase_uid) REFERENCES users (firebase_uid),
      UNIQUE(post_id, firebase_uid)
    )
  `);
});

//ランキング取得API
app.get('/api/rankings', (req, res) => {
  const category = req.query.category;
  let query = `
    SELECT
      p.id,
      p.firebase_uid,
      p.content,
      p.is_truth,
      p.category,
      u.username,
      SUM(CASE WHEN v.vote_type = 'truth' THEN 1 ELSE 0 END) AS truth_votes,
      SUM(CASE WHEN v.vote_type = 'lie' THEN 1 ELSE 0 END) AS lie_votes,
      (SUM(CASE WHEN v.vote_type = 'truth' THEN 1 ELSE 0 END) + SUM(CASE WHEN v.vote_type = 'lie' THEN 1 ELSE 0 END)) AS total_votes
    FROM posts p
    LEFT JOIN users u ON p.firebase_uid = u.firebase_uid
    LEFT JOIN votes v ON p.id = v.post_id
  `;
  const params = [];
  const conditions = [];

  if (category && category !== 'all') {
    conditions.push('p.category = ?');
    params.push(category);
  }

  if (conditions.length > 0) {
    query += ' WHERE ' + conditions.join(' AND ');
  }

  query += `
    GROUP BY p.id
    HAVING total_votes > 0 -- 投票が0の投稿はランキングに含めない
    ORDER BY total_votes DESC, p.created_at DESC -- 投票数でソートし、同数の場合は新しいものが上位
    LIMIT 20
  `;

  db.all(query, params, (err, rows) => {
    if (err) {
      console.error('ランキング取得エラー:', err);
      return res.status(500).json({ error: 'ランキングの取得に失敗しました' });
    }
    const rankings = rows.map((row, index) => ({
      id: row.id,
      content: row.content,
      username: row.username,
      category: row.category,
      truthVotes: row.truth_votes || 0,
      lieVotes: row.lie_votes || 0,
      totalVotes: row.total_votes || 0,
      rank: index + 1 // フロントエンドでの表示用にランクを追加
    }));
    res.json({ rankings });
  });
});


router.get('/users/profile/:firebase_uid', (req, res) => {
  const { firebase_uid } = req.params;

  db.get(
    'SELECT * FROM users WHERE firebase_uid = ?',
    [firebase_uid],
    (err, row) => {
      if (err) {
        console.error('プロフィール取得エラー:', err);
        return res.status(500).json({ error: 'サーバーエラーが発生しました' });
      }
      if (!row) {
        return res.status(404).json({ error: 'ユーザーが見つかりません' });
      }

      res.json(row);
    }
  );
});
// ユーザー作成API
app.post('/api/users', (req, res) => {
  const { firebase_uid, anonymous_id, username, email, photo_url } = req.body;
db.run(
    `INSERT INTO users (firebase_uid, anonymous_id, username, email, photo_url)
     VALUES (?, ?, ?, ?, ?)
     ON CONFLICT(firebase_uid) DO UPDATE SET
      anonymous_id = excluded.anonymous_id,
      username = excluded.username,
      email = excluded.email,
      photo_url = excluded.photo_url,
      updated_at = CURRENT_TIMESTAMP
    `,
    [firebase_uid, anonymous_id, username, email, photo_url],
    function (err) {
      if (err) {
        console.error('ユーザー作成エラー:', err);
        return res.status(500).json({ error: 'ユーザー作成に失敗しました' });
      }
      res.json({
        user_id: this.lastID,
        firebase_uid,
        anonymous_id,
        username,
        email,
        photo_url,
      });
    }
  );
});


// そして更新APIも以下のように修正
app.put('/api/users/:userId', (req, res) => {
  const { userId } = req.params;
  const { username, email, bio } = req.body;

  // 入力検証
  if (!username || username.trim().length === 0) {
    return res.status(400).json({ error: 'ユーザー名は必須です' });
  }

  db.run(
    'UPDATE users SET username = ?, email = ?, bio = ?, updated_at = CURRENT_TIMESTAMP WHERE user_id = ?',
    [username.trim(), email, bio, userId],
    function (err) {
      if (err) {
        console.error('ユーザー更新エラー:', err);
        return res.status(500).json({ error: 'ユーザー更新に失敗しました' });
      }
      
      if (this.changes === 0) {
        return res.status(404).json({ error: 'ユーザーが見つかりません' });
      }
      
      // 更新されたユーザー情報を返す
      db.get(
        'SELECT * FROM users WHERE user_id = ?',
        [userId],
        (err, row) => {
          if (err) {
            console.error('ユーザー取得エラー:', err);
            return res.status(500).json({ error: 'ユーザー情報の取得に失敗しました' });
          }
          
          res.json({
            user_id: row.user_id,
            anonymous_id: row.anonymous_id,
            username: row.username,
            email: row.email,
            bio: row.bio,
            created_at: row.created_at,
            updated_at: row.updated_at
          });
        }
      );
    }
  );
});


// 投稿作成API
app.post('/api/posts', (req, res) => {
  const { firebase_uid, content, is_truth, category } = req.body;

  db.run(
    'INSERT INTO posts (firebase_uid, content, is_truth, category) VALUES (?, ?, ?, ?)',
    [firebase_uid, content, is_truth ? 1 : 0, category],
    function (err) {
      if (err) {
        console.error('投稿作成エラー:', err);
        return res.status(500).json({ error: '投稿作成に失敗しました' });
      }
      res.json({ success: true, post_id: this.lastID });
    }
  );
});

// 投稿取得API
app.get('/api/posts', (req, res) => {
  const { firebase_uid } = req.query;
  
  // 投稿を取得するクエリ（user_idも含める）
  const query = `
    SELECT 
      p.id, 
      p.content, 
      p.is_truth, 
      p.category,
      p.created_at as timestamp,
      p.firebase_uid,
      u.username,
      COALESCE(truth_votes.count, 0) as truth_votes,
      COALESCE(lie_votes.count, 0) as lie_votes,
      COALESCE(comments.count, 0) as comments,
      COALESCE(likes.count, 0) as likes,
      COALESCE(shares.count, 0) as shares,
      user_votes.vote_type as user_vote,
      CASE WHEN user_likes.firebase_uid IS NOT NULL THEN 1 ELSE 0 END as userLiked,
      CASE WHEN reveals.firebase_uid IS NOT NULL THEN 1 ELSE 0 END as revealed
    FROM posts p
    LEFT JOIN users u ON p.firebase_uid = u.firebase_uid
    LEFT JOIN (
      SELECT post_id, COUNT(*) as count 
      FROM votes 
      WHERE vote_type = 'truth' 
      GROUP BY post_id
    ) truth_votes ON p.id = truth_votes.post_id
    LEFT JOIN (
      SELECT post_id, COUNT(*) as count 
      FROM votes 
      WHERE vote_type = 'lie' 
      GROUP BY post_id
    ) lie_votes ON p.id = lie_votes.post_id
    LEFT JOIN (
      SELECT post_id, COUNT(*) as count 
      FROM comments 
      GROUP BY post_id
    ) comments ON p.id = comments.post_id
    LEFT JOIN (
      SELECT post_id, COUNT(*) as count 
      FROM likes 
      GROUP BY post_id
    ) likes ON p.id = likes.post_id
    LEFT JOIN (
      SELECT post_id, COUNT(*) as count 
      FROM shares 
      GROUP BY post_id
    ) shares ON p.id = shares.post_id
    LEFT JOIN votes user_votes ON p.id = user_votes.post_id AND user_votes.firebase_uid = ?
    LEFT JOIN likes user_likes ON p.id = user_likes.post_id AND user_likes.firebase_uid = ?
    LEFT JOIN post_reveals reveals ON p.id = reveals.post_id AND reveals.firebase_uid = ?
    ORDER BY p.created_at DESC
  `;
  
  db.all(query, [firebase_uid, firebase_uid, firebase_uid], (err, rows) => {
    if (err) {
      console.error('投稿取得エラー:', err);
      return res.status(500).json({ error: '投稿の取得に失敗しました' });
    }
    res.json({ posts: rows });
  });
});
// 投票API
app.post('/api/votes', (req, res) => {
  const { post_id, firebase_uid, vote_type } = req.body;

  db.run(
    'INSERT OR REPLACE INTO votes (post_id, firebase_uid, vote_type) VALUES (?, ?, ?)',
    [post_id, firebase_uid, vote_type],
    function (err) {
      if (err) {
        console.error('投票エラー:', err);
        return res.status(500).json({ error: '投票に失敗しました' });
      }
      res.json({ success: true });
    }
  );
});

// いいねAPI
app.post('/api/likes', (req, res) => {
  const { post_id, firebase_uid } = req.body;

  db.get(
    'SELECT * FROM likes WHERE post_id = ? AND firebase_uid = ?',
    [post_id, firebase_uid],
    (err, row) => {
      if (err) {
        console.error('いいね確認エラー:', err);
        return res.status(500).json({ error: 'いいねに失敗しました' });
      }

      if (row) {
        // いいねを取り消し
        db.run(
          'DELETE FROM likes WHERE post_id = ? AND firebase_uid = ?',
          [post_id, firebase_uid],
          (err) => {
            if (err) {
              console.error('いいね取り消しエラー:', err);
              return res.status(500).json({ error: 'いいねに失敗しました' });
            }
            res.json({ success: true, action: 'unliked' });
          }
        );
      } else {
        // いいねを追加
        db.run(
          'INSERT INTO likes (post_id, firebase_uid) VALUES (?, ?)',
          [post_id, firebase_uid],
          function (err) {
            if (err) {
              console.error('いいね追加エラー:', err);
              return res.status(500).json({ error: 'いいねに失敗しました' });
            }
            res.json({ success: true, action: 'liked' });
          }
        );
      }
    }
  );
});

// シェアAPI
app.post('/api/shares', (req, res) => {
  const { post_id, firebase_uid } = req.body;

  db.run(
    'INSERT INTO shares (post_id, firebase_uid) VALUES (?, ?)',
    [post_id, firebase_uid],
    function (err) {
      if (err) {
        console.error('シェアエラー:', err);
        return res.status(500).json({ error: 'シェアに失敗しました' });
      }
      res.json({ success: true });
    }
  );
});

// 答え公開API
app.post('/api/posts/:postId/reveal', (req, res) => {
  const { postId } = req.params;
  const { firebase_uid } = req.body;

  db.run(
    'INSERT OR REPLACE INTO post_reveals (post_id, firebase_uid) VALUES (?, ?)',
    [postId, firebase_uid],
    function (err) {
      if (err) {
        console.error('答え公開エラー:', err);
        return res.status(500).json({ error: '答えの公開に失敗しました' });
      }
      res.json({ success: true });
    }
  );
});


// 投稿削除API
app.delete('/api/posts/:id', (req, res) => {
  const postId = req.params.id;
  const { firebase_uid } = req.body;
  
  // 投稿が存在し、削除権限があるかチェック
  const checkQuery = 'SELECT firebase_uid FROM posts WHERE id = ?';
  db.get(checkQuery, [postId], (err, row) => {
    if (err) {
      console.error('投稿削除エラー:', err);
      return res.status(500).json({ error: '投稿の削除に失敗しました' });
    }
    
    if (!row) {
      return res.status(404).json({ error: '投稿が見つかりません' });
    }
    
    if (row.firebase_uid !== firebase_uid) {
      return res.status(403).json({ error: '削除権限がありません' });
    }
    
    // 投稿を削除
    const deleteQuery = 'DELETE FROM posts WHERE id = ?';
    db.run(deleteQuery, [postId], (err) => {
      if (err) {
        console.error('投稿削除エラー:', err);
        return res.status(500).json({ error: '投稿の削除に失敗しました' });
      }
      res.json({ message: '投稿が削除されました' });
    });
  });
});

// 投稿編集API
app.put('/api/posts/:id', (req, res) => {
  const postId = req.params.id;
  const { firebase_uid, content } = req.body;
  
  if (!content || content.trim().length === 0) {
    return res.status(400).json({ error: '投稿内容が空です' });
  }
  
  // 投稿が存在し、編集権限があるかチェック
  const checkQuery = 'SELECT firebase_uid FROM posts WHERE id = ?';
  db.get(checkQuery, [postId], (err, row) => {
    if (err) {
      console.error('投稿更新エラー:', err);
      return res.status(500).json({ error: '投稿の更新に失敗しました' });
    }
    
    if (!row) {
      return res.status(404).json({ error: '投稿が見つかりません' });
    }
    
    if (row.firebase_uid !== firebase_uid) {
      return res.status(403).json({ error: '編集権限がありません' });
    }
    
    // 投稿を更新（SQLiteではNOW()は使えないのでCURRENT_TIMESTAMPを使用）
    const updateQuery = 'UPDATE posts SET content = ? WHERE id = ?';
    db.run(updateQuery, [content, postId], (err) => {
      if (err) {
        console.error('投稿更新エラー:', err);
        return res.status(500).json({ error: '投稿の更新に失敗しました' });
      }
      res.json({ message: '投稿が更新されました' });
    });
  });
});
// コメント追加API
app.post('/api/posts/:postId/comments', (req, res) => {
  const { postId } = req.params;
  const { firebase_uid, content } = req.body;

  db.run(
    'INSERT INTO comments (post_id, firebase_uid, content) VALUES (?, ?, ?)',
    [postId, firebase_uid, content],
    function (err) {
      if (err) {
        console.error('コメント追加エラー:', err);
        return res.status(500).json({ error: 'コメント追加に失敗しました' });
      }
      res.json({ success: true });
    }
  );
});

// 時間フォーマット関数
function formatTimestamp(timestamp) {
  const now = new Date();
  const postTime = new Date(timestamp);
  const diffMs = now - postTime;
  const diffMins = Math.floor(diffMs / 60000);
  const diffHours = Math.floor(diffMins / 60);
  const diffDays = Math.floor(diffHours / 24);

  if (diffMins < 1) return 'たった今';
  if (diffMins < 60) return `${diffMins}分前`;
  if (diffHours < 24) return `${diffHours}時間前`;
  if (diffDays < 7) return `${diffDays}日前`;
  return postTime.toLocaleDateString('ja-JP');
}

// サーバー起動
app.listen(PORT, () => {
  console.log(`DoubtSNS Backend Server running on port ${PORT}`);
  console.log(`API Base URL: http://localhost:${PORT}/api`);
});

// エラーハンドリング
process.on('uncaughtException', (err) => {
  console.error('Uncaught Exception:', err);
});

process.on('unhandledRejection', (err) => {
  console.error('Unhandled Rejection:', err);
});

app.use('/api', router);