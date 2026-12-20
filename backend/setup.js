const sqlite3 = require('sqlite3').verbose();
const path = require('path');

// データベースファイルのパス
const dbPath = path.join(__dirname, 'doubt_sns.db');

// データベース接続
const db = new sqlite3.Database(dbPath, (err) => {
  if (err) {
    console.error('データベース接続エラー:', err);
    process.exit(1);
  }
  console.log('SQLiteデータベースに接続しました');
});

// テーブル作成
const createTables = () => {
  return new Promise((resolve, reject) => {
    db.serialize(() => {
      // ユーザーテーブル
      db.run(`
  CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    anonymous_id TEXT UNIQUE NOT NULL,
    username TEXT NOT NULL,
    bio TEXT,
    profile_image TEXT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
  )
`, (err) => {
  if (err) {
    console.error('usersテーブル作成エラー:', err);
    reject(err);
    return;
  }
  console.log('✓ usersテーブルが作成されました');
});

      // 投稿テーブル
      db.run(`
        CREATE TABLE IF NOT EXISTS posts (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL,
          content TEXT NOT NULL,
          is_truth BOOLEAN NOT NULL,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY (user_id) REFERENCES users(id)
        )
      `, (err) => {
        if (err) {
          console.error('postsテーブル作成エラー:', err);
          reject(err);
          return;
        }
        console.log('✓ postsテーブルが作成されました');
      });

      // 投票テーブル
      db.run(`
        CREATE TABLE IF NOT EXISTS votes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          post_id INTEGER NOT NULL,
          user_id INTEGER NOT NULL,
          vote_type TEXT NOT NULL CHECK (vote_type IN ('truth', 'lie')),
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY (post_id) REFERENCES posts(id),
          FOREIGN KEY (user_id) REFERENCES users(id),
          UNIQUE(post_id, user_id)
        )
      `, (err) => {
        if (err) {
          console.error('votesテーブル作成エラー:', err);
          reject(err);
          return;
        }
        console.log('✓ votesテーブルが作成されました');
      });

      // いいねテーブル
      db.run(`
        CREATE TABLE IF NOT EXISTS likes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          post_id INTEGER NOT NULL,
          user_id INTEGER NOT NULL,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY (post_id) REFERENCES posts(id),
          FOREIGN KEY (user_id) REFERENCES users(id),
          UNIQUE(post_id, user_id)
        )
      `, (err) => {
        if (err) {
          console.error('likesテーブル作成エラー:', err);
          reject(err);
          return;
        }
        console.log('✓ likesテーブルが作成されました');
      });

      // シェアテーブル
      db.run(`
        CREATE TABLE IF NOT EXISTS shares (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          post_id INTEGER NOT NULL,
          user_id INTEGER NOT NULL,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY (post_id) REFERENCES posts(id),
          FOREIGN KEY (user_id) REFERENCES users(id)
        )
      `, (err) => {
        if (err) {
          console.error('sharesテーブル作成エラー:', err);
          reject(err);
          return;
        }
        console.log('✓ sharesテーブルが作成されました');
      });

      // コメントテーブル
      db.run(`
        CREATE TABLE IF NOT EXISTS comments (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          post_id INTEGER NOT NULL,
          user_id INTEGER NOT NULL,
          content TEXT NOT NULL,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY (post_id) REFERENCES posts(id),
          FOREIGN KEY (user_id) REFERENCES users(id)
        )
      `, (err) => {
        if (err) {
          console.error('commentsテーブル作成エラー:', err);
          reject(err);
          return;
        }
        console.log('✓ commentsテーブルが作成されました');
      });

      // 答え公開テーブル
      db.run(`
        CREATE TABLE IF NOT EXISTS reveals (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          post_id INTEGER NOT NULL,
          user_id INTEGER NOT NULL,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY (post_id) REFERENCES posts(id),
          FOREIGN KEY (user_id) REFERENCES users(id),
          UNIQUE(post_id, user_id)
        )
      `, (err) => {
        if (err) {
          console.error('revealsテーブル作成エラー:', err);
          reject(err);
          return;
        }
        console.log('✓ revealsテーブルが作成されました');
        resolve();
      });
    });
  });
};

// インデックス作成
const createIndexes = () => {
  return new Promise((resolve, reject) => {
    db.serialize(() => {
      db.run('CREATE INDEX IF NOT EXISTS idx_posts_created_at ON posts(created_at DESC)', (err) => {
        if (err) console.error('インデックス作成エラー:', err);
        else console.log('✓ posts用インデックスが作成されました');
      });

      db.run('CREATE INDEX IF NOT EXISTS idx_votes_post_id ON votes(post_id)', (err) => {
        if (err) console.error('インデックス作成エラー:', err);
        else console.log('✓ votes用インデックスが作成されました');
      });

      db.run('CREATE INDEX IF NOT EXISTS idx_likes_post_id ON likes(post_id)', (err) => {
        if (err) console.error('インデックス作成エラー:', err);
        else console.log('✓ likes用インデックスが作成されました');
      });

      db.run('CREATE INDEX IF NOT EXISTS idx_comments_post_id ON comments(post_id)', (err) => {
        if (err) console.error('インデックス作成エラー:', err);
        else console.log('✓ comments用インデックスが作成されました');
        resolve();
      });
    });
  });
};

// メイン処理
const main = async () => {
  try {
    console.log('データベースのセットアップを開始します...');
    await createTables();
    await createIndexes();
    console.log('✅ データベースのセットアップが完了しました！');
  } catch (error) {
    console.error('❌ セットアップエラー:', error);
  } finally {
    db.close((err) => {
      if (err) {
        console.error('データベース切断エラー:', err);
      } else {
        console.log('データベース接続を閉じました');
      }
      process.exit(0);
    });
  }
};

// スクリプト実行
main();