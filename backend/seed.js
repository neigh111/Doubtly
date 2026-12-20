// seed.js - テストデータ投入スクリプト
const sqlite3 = require('sqlite3').verbose();
const crypto = require('crypto');

const generateAnonymousId = () => {
  return 'ユーザー#' + crypto.randomBytes(2).toString('hex').toUpperCase();
};

const db = new sqlite3.Database('./doubt_sns.db');

console.log('テストデータを投入しています...');

const samplePosts = [
  {
    content: '今朝、電車で有名人を見かけました。声をかけようか迷いましたが、結局話しかけることができませんでした。',
    is_truth: true
  },
  {
    content: '昨日コンビニで1万円札を出したら、お釣りを2倍もらってしまいました。気づいて返しに行きました。',
    is_truth: false
  },
  {
    content: '友人の結婚式で、間違えて新郎の元カノの名前を呼んでしまい、会場が凍りつきました。',
    is_truth: true
  },
  {
    content: '宝くじで10万円当たったので、家族に内緒でへそくりにしています。',
    is_truth: false
  },
  {
    content: 'カフェで隣の席の人が私の大学の同級生でした。10年ぶりの再会で驚きました。',
    is_truth: true
  }
];

db.serialize(() => {
  // ユーザー作成
  const userIds = [];
  for (let i = 0; i < 5; i++) {
    const anonymousId = generateAnonymousId();
    db.run(
      'INSERT INTO users (anonymous_id) VALUES (?)',
      [anonymousId],
      function() {
        userIds.push(this.lastID);
        
        if (userIds.length === 5) {
          // 投稿作成
          samplePosts.forEach((post, index) => {
            const userId = userIds[index];
            db.run(
              'INSERT INTO posts (user_id, content, is_truth) VALUES (?, ?, ?)',
              [userId, post.content, post.is_truth],
              function() {
                const postId = this.lastID;
                
                // ランダムな投票を追加
                const voteCount = Math.floor(Math.random() * 30) + 10;
                for (let j = 0; j < voteCount; j++) {
                  const voterId = userIds[Math.floor(Math.random() * userIds.length)];
                  const voteType = Math.random() > 0.5 ? 'truth' : 'lie';
                  
                  db.run(
                    'INSERT OR IGNORE INTO votes (post_id, user_id, vote_type) VALUES (?, ?, ?)',
                    [postId, voterId, voteType]
                  );
                }
              }
            );
          });
          
          console.log('テストデータの投入が完了しました！');
        }
      }
    );
  }
});

db.close();

// .env.example
PORT=3001
NODE_ENV=development
DB_PATH=./doubt_sns.db

# セキュリティ設定
CORS_ORIGIN=http://localhost:3000
RATE_LIMIT_WINDOW=15
RATE_LIMIT_MAX=100

# ログ設定
LOG_LEVEL=info