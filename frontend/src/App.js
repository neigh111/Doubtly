import React, { useState, useEffect } from 'react';
import { Heart, MessageCircle, RotateCcw, Send, Plus, ThumbsUp, ThumbsDown, Eye, EyeOff, Zap } from 'lucide-react';

const API_BASE_URL = 'http://localhost:3001/api';

const DoubtSNS = () => {
  const [posts, setPosts] = useState([]);
  const [newPost, setNewPost] = useState('');
  const [postType, setPostType] = useState('truth');
  const [activeTab, setActiveTab] = useState('timeline');
  const [currentUser, setCurrentUser] = useState(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState(null);
  const [showComments, setShowComments] = useState({});
  const [commentTexts, setCommentTexts] = useState({});
  const [showProfile, setShowProfile] = useState(false);
  const [editingUsername, setEditingUsername] = useState('');

  // ユーザー初期化
  useEffect(() => {
    initializeUser();
  }, []);

  // 投稿取得
  useEffect(() => {
    if (currentUser) {
      fetchPosts();
    }
  }, [currentUser]);

const initializeUser = async () => {
  try {
    const response = await fetch(`${API_BASE_URL}/users`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
      },
    });
    
    const data = await response.json();
    setCurrentUser(data);
  } catch (error) {
    console.error('ユーザー初期化エラー:', error);
    setError('ユーザー初期化に失敗しました');
  }
};

const fetchPosts = async () => {
  try {
    setLoading(true);
    const response = await fetch(`${API_BASE_URL}/posts?user_id=${currentUser.user_id}`);
    const data = await response.json();
    setPosts(data.posts || []);
  } catch (error) {
    console.error('投稿取得エラー:', error);
    setError('投稿の取得に失敗しました');
  } finally {
    setLoading(false);
  }
};

const handleVote = async (postId, voteType) => {
  try {
    const response = await fetch(`${API_BASE_URL}/votes`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        post_id: postId,
        user_id: currentUser.user_id,
        vote_type: voteType
      }),
    });
    
    if (response.ok) {
      fetchPosts(); // 投稿を再取得
    }
  } catch (error) {
    console.error('投票エラー:', error);
    setError('投票に失敗しました');
  }
};

  const handleReveal = async (postId) => {
  try {
    const response = await fetch(`${API_BASE_URL}/posts/${postId}/reveal`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        user_id: currentUser.user_id
      }),
    });
    
    if (response.ok) {
      fetchPosts(); // 投稿を再取得
    }
  } catch (error) {
    console.error('公開エラー:', error);
    setError('答えの公開に失敗しました');
  }
};

 const submitPost = async () => {
  if (!newPost.trim()) return;
  
  try {
    setLoading(true);
    const response = await fetch(`${API_BASE_URL}/posts`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        user_id: currentUser.user_id,
        content: newPost,
        is_truth: postType === 'truth'
      }),
    });
    
    if (response.ok) {
      setNewPost('');
      setActiveTab('timeline');
      fetchPosts(); // 投稿を再取得
    }
  } catch (error) {
    console.error('投稿エラー:', error);
    setError('投稿に失敗しました');
  } finally {
    setLoading(false);
  }
};
const handleLike = async (postId) => {
  try {
    const response = await fetch(`${API_BASE_URL}/likes`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        post_id: postId,
        user_id: currentUser.user_id
      }),
    });
    
    if (response.ok) {
      fetchPosts(); // 投稿を再取得
    }
  } catch (error) {
    console.error('いいねエラー:', error);
    setError('いいねに失敗しました');
  }
};

const handleShare = async (postId) => {
  try {
    const response = await fetch(`${API_BASE_URL}/shares`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        post_id: postId,
        user_id: currentUser.user_id
      }),
    });
    
    if (response.ok) {
      alert('シェアしました！');
      fetchPosts(); // 投稿を再取得
    }
  } catch (error) {
    console.error('シェアエラー:', error);
    setError('シェアに失敗しました');
  }
};

const handleAddComment = async (postId, content) => {
  if (!content.trim()) return;
  
  try {
    const response = await fetch(`${API_BASE_URL}/posts/${postId}/comments`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        user_id: currentUser.user_id,
        content: content
      }),
    });
    
    if (response.ok) {
      setCommentTexts(prev => ({ ...prev, [postId]: '' }));
      fetchComments(postId);
    }
  } catch (error) {
    console.error('コメントエラー:', error);
    setError('コメントに失敗しました');
  }
};

const fetchComments = async (postId) => {
  try {
    const response = await fetch(`${API_BASE_URL}/posts/${postId}/comments`);
    const data = await response.json();
    // コメント表示の実装は必要に応じて
  } catch (error) {
    console.error('コメント取得エラー:', error);
  }
};

const handleUpdateProfile = async () => {
  if (!editingUsername.trim()) return;
  
  try {
    const response = await fetch(`${API_BASE_URL}/users/${currentUser.user_id}`, {
      method: 'PUT',
      headers: {
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        username: editingUsername
      }),
    });
    
    if (response.ok) {
      setCurrentUser(prev => ({ ...prev, username: editingUsername }));
      setShowProfile(false);
      setEditingUsername('');
      alert('プロフィールが更新されました');
    }
  } catch (error) {
    console.error('プロフィール更新エラー:', error);
    setError('プロフィールの更新に失敗しました');
  }
};

  const getVotePercentage = (post, type) => {
    const total = post.truthVotes + post.lieVotes;
    if (total === 0) return 0;
    return type === 'truth' 
      ? Math.round((post.truthVotes / total) * 100)
      : Math.round((post.lieVotes / total) * 100);
  };

  const PostCard = ({ post }) => (
    <div className="bg-gray-800/50 backdrop-blur-sm border border-gray-700/50 rounded-2xl p-6 mb-4 hover:bg-gray-800/70 transition-all duration-300 hover:scale-[1.01] hover:shadow-2xl">
      <div className="flex items-start space-x-4">
        <div className="w-12 h-12 bg-gradient-to-br from-indigo-500 via-purple-500 to-pink-500 rounded-full flex items-center justify-center text-white font-bold text-sm shadow-lg">
          {post.username.slice(-2)}
        </div>
        <div className="flex-1 min-w-0">
          <div className="flex items-center space-x-3 mb-2">
            <span className="font-semibold text-gray-200">{post.username}</span>
            <span className="text-gray-500">·</span>
            <span className="text-gray-400 text-sm">{post.timestamp}</span>
          </div>
          
          <p className="text-gray-100 mb-6 leading-relaxed text-[15px]">{post.content}</p>
          
          {/* Vote Section */}
          <div className="space-y-4">
            {!post.userVote && !post.revealed && (
              <div className="flex space-x-3">
                <button
                  onClick={() => handleVote(post.id, 'truth')}
                  className="flex-1 bg-gradient-to-r from-emerald-500 to-teal-500 hover:from-emerald-600 hover:to-teal-600 text-white px-5 py-3 rounded-xl text-sm font-semibold transition-all duration-200 flex items-center justify-center space-x-2 shadow-lg hover:shadow-emerald-500/25"
                >
                  <ThumbsUp size={16} />
                  <span>真実</span>
                </button>
                <button
                  onClick={() => handleVote(post.id, 'lie')}
                  className="flex-1 bg-gradient-to-r from-rose-500 to-red-500 hover:from-rose-600 hover:to-red-600 text-white px-5 py-3 rounded-xl text-sm font-semibold transition-all duration-200 flex items-center justify-center space-x-2 shadow-lg hover:shadow-rose-500/25"
                >
                  <ThumbsDown size={16} />
                  <span>嘘</span>
                </button>
              </div>
            )}
            
            {/* Vote Results */}
            <div className="space-y-3">
              <div className="flex items-center justify-between">
                <div className="flex items-center space-x-6">
                  <span className="flex items-center space-x-2 text-emerald-400">
                    <ThumbsUp size={16} />
                    <span className="font-medium">{post.truthVotes}</span>
                    <span className="text-gray-400">({getVotePercentage(post, 'truth')}%)</span>
                  </span>
                  <span className="flex items-center space-x-2 text-rose-400">
                    <ThumbsDown size={16} />
                    <span className="font-medium">{post.lieVotes}</span>
                    <span className="text-gray-400">({getVotePercentage(post, 'lie')}%)</span>
                  </span>
                </div>
                {(post.userVote || post.revealed) && (
                  <button
                    onClick={() => handleReveal(post.id)}
                    className="flex items-center space-x-2 text-indigo-400 hover:text-indigo-300 transition-colors text-sm font-medium"
                    disabled={post.revealed}
                  >
                    {post.revealed ? <Eye size={16} /> : <EyeOff size={16} />}
                    <span>{post.revealed ? '公開済み' : '答えを見る'}</span>
                  </button>
                )}
              </div>
              
              {/* Progress Bars */}
              <div className="space-y-2">
                <div className="w-full bg-gray-700 rounded-full h-2">
                  <div 
                    className="bg-gradient-to-r from-emerald-500 to-teal-500 h-2 rounded-full transition-all duration-500 shadow-sm"
                    style={{ width: `${getVotePercentage(post, 'truth')}%` }}
                  ></div>
                </div>
                <div className="w-full bg-gray-700 rounded-full h-2">
                  <div 
                    className="bg-gradient-to-r from-rose-500 to-red-500 h-2 rounded-full transition-all duration-500 shadow-sm"
                    style={{ width: `${getVotePercentage(post, 'lie')}%` }}
                  ></div>
                </div>
              </div>
              
              {/* Answer Reveal */}
              {post.revealed && (
                <div className={`p-4 rounded-xl border-l-4 backdrop-blur-sm ${
                  post.actualTruth 
                    ? 'bg-emerald-900/30 border-emerald-400 text-emerald-300' 
                    : 'bg-rose-900/30 border-rose-400 text-rose-300'
                }`}>
                  <div className="flex items-center space-x-2">
                    {post.actualTruth ? <ThumbsUp size={18} /> : <ThumbsDown size={18} />}
                    <span className="font-semibold">
                      答え: {post.actualTruth ? '真実でした！' : '嘘でした！'}
                    </span>
                  </div>
                  {post.userVote && (
                    <p className="text-sm mt-2 opacity-90">
                      あなたの予想: {post.userVote === 'truth' ? '真実' : '嘘'} 
                      {(post.userVote === 'truth' && post.actualTruth) || (post.userVote === 'lie' && !post.actualTruth) 
                        ? ' ✅ 正解!' : ' ❌ 不正解'}
                    </p>
                  )}
                </div>
              )}
            </div>
          </div>
          
          {/* Actions */}
			<div className="flex items-center justify-between mt-6 text-gray-400">
			  <button 
			    onClick={() => setShowComments(prev => ({ ...prev, [post.id]: !prev[post.id] }))}
			    className="flex items-center space-x-2 hover:text-indigo-400 transition-colors"
			  >
			    <MessageCircle size={18} />
			    <span className="text-sm font-medium">{post.comments}</span>
			  </button>
			  <button 
			    onClick={() => handleShare(post.id)}
			    className="flex items-center space-x-2 hover:text-emerald-400 transition-colors"
			  >
			    <RotateCcw size={18} />
			    <span className="text-sm font-medium">シェア</span>
			  </button>
			  <button 
			    onClick={() => handleLike(post.id)}
			    className={`flex items-center space-x-2 transition-colors ${
			      post.userLiked ? 'text-rose-400' : 'hover:text-rose-400'
			    }`}
			  >
			    <Heart size={18} className={post.userLiked ? 'fill-current' : ''} />
			    <span className="text-sm font-medium">{post.likes}</span>
			  </button>
			</div>

			{/* Comments Section */}
			{showComments[post.id] && (
			  <div className="mt-4 pt-4 border-t border-gray-700">
			    <div className="flex space-x-2">
			      <input
			        type="text"
			        value={commentTexts[post.id] || ''}
			        onChange={(e) => setCommentTexts(prev => ({ ...prev, [post.id]: e.target.value }))}
			        placeholder="コメントを追加..."
			        className="flex-1 px-3 py-2 bg-gray-700 border border-gray-600 rounded-lg text-sm text-gray-200 placeholder-gray-400 focus:outline-none focus:ring-2 focus:ring-indigo-500"
			        onKeyPress={(e) => {
			          if (e.key === 'Enter') {
			            handleAddComment(post.id, commentTexts[post.id]);
			          }
			        }}
			      />
			      <button
			        onClick={() => handleAddComment(post.id, commentTexts[post.id])}
			        className="px-3 py-2 bg-indigo-500 hover:bg-indigo-600 text-white rounded-lg text-sm transition-colors"
			      >
			        送信
			      </button>
			    </div>
			  </div>
			)}
        </div>
      </div>
    </div>
  );

  return (
    <div className="max-w-md mx-auto bg-gradient-to-br from-gray-900 via-gray-800 to-gray-900 min-h-screen">
      {/* Error Toast */}
      {error && (
        <div className="fixed top-4 left-4 right-4 z-50 bg-gradient-to-r from-red-500 to-rose-500 text-white p-4 rounded-xl shadow-2xl backdrop-blur-sm">
          <div className="flex justify-between items-center">
            <span className="font-medium">{error}</span>
            <button 
              onClick={() => setError(null)}
              className="text-white hover:text-gray-200 text-xl"
            >
              ×
            </button>
          </div>
        </div>
      )}

      {/* Loading Overlay */}
      {loading && (
        <div className="fixed inset-0 bg-black/60 backdrop-blur-sm z-40 flex items-center justify-center">
          <div className="bg-gray-800/90 backdrop-blur-sm p-6 rounded-2xl border border-gray-700/50">
            <div className="animate-spin rounded-full h-10 w-10 border-2 border-indigo-500 border-t-transparent mx-auto"></div>
            <p className="mt-3 text-sm text-gray-300">読み込み中...</p>
          </div>
        </div>
      )}

      {/* Header */}
      <div className="bg-gray-800/80 backdrop-blur-md border-b border-gray-700/50 sticky top-0 z-10">
  <div className="px-6 py-4">
    <div className="flex items-center justify-between">
      <div className="flex items-center space-x-2">
        <Eye className="text-indigo-400" size={24} />
        <h1 className="text-2xl font-bold bg-gradient-to-r from-indigo-400 to-purple-400 bg-clip-text text-transparent">
          DoubtSNS
        </h1>
      </div>
      {currentUser && (
        <button
          onClick={() => setShowProfile(true)}
          className="w-8 h-8 bg-gradient-to-br from-indigo-500 to-purple-500 rounded-full flex items-center justify-center text-white text-sm font-bold"
        >
          {currentUser.username ? currentUser.username.slice(0, 2) : 'U'}
        </button>
      )}
    </div>
    <p className="text-sm text-gray-400 text-center mt-2">真実か嘘かを推理しよう</p>
    {currentUser && (
      <p className="text-xs text-gray-500 text-center mt-1">
        ようこそ、{currentUser.username}さん！
      </p>
    )}
  </div>
        
        {/* Tab Navigation */}
        <div className="flex">
          <button
            onClick={() => setActiveTab('timeline')}
            className={`flex-1 py-4 text-center font-semibold transition-all duration-200 ${
              activeTab === 'timeline'
                ? 'text-indigo-400 border-b-2 border-indigo-400 bg-indigo-400/10'
                : 'text-gray-400 hover:text-gray-300'
            }`}
          >
            タイムライン
          </button>
          <button
            onClick={() => setActiveTab('post')}
            className={`flex-1 py-4 text-center font-semibold transition-all duration-200 ${
              activeTab === 'post'
                ? 'text-indigo-400 border-b-2 border-indigo-400 bg-indigo-400/10'
                : 'text-gray-400 hover:text-gray-300'
            }`}
          >
            投稿する
          </button>
        </div>
      </div>

      {/* Content */}
      {!currentUser ? (
        <div className="flex items-center justify-center h-64">
          <div className="text-center">
            <div className="animate-spin rounded-full h-12 w-12 border-2 border-indigo-500 border-t-transparent mx-auto mb-4"></div>
            <p className="text-gray-400">初期化中...</p>
          </div>
        </div>
      ) : activeTab === 'timeline' && (
        <div className="p-4 pb-20">
          {posts.length === 0 ? (
            <div className="text-center py-12">
              <div className="w-16 h-16 bg-gradient-to-br from-indigo-500 to-purple-500 rounded-full flex items-center justify-center mx-auto mb-4">
                <Eye className="text-white" size={24} />
              </div>
              <p className="text-gray-400 mb-6">まだ投稿がありません</p>
              <button
                onClick={() => setActiveTab('post')}
                className="bg-gradient-to-r from-indigo-500 to-purple-500 hover:from-indigo-600 hover:to-purple-600 text-white px-8 py-3 rounded-xl font-semibold shadow-lg hover:shadow-indigo-500/25 transition-all duration-200"
              >
                最初の投稿をしてみましょう！
              </button>
            </div>
          ) : (
            posts.map(post => (
              <PostCard key={post.id} post={post} />
            ))
          )}
        </div>
      )}

      {activeTab === 'post' && (
        <div className="p-4 pb-20">
          <div className="bg-gray-800/50 backdrop-blur-sm rounded-2xl p-6 border border-gray-700/50">
            <h3 className="font-bold text-gray-200 mb-6 text-lg">新しい投稿</h3>
            
            {/* Post Type Selection */}
            <div className="mb-6">
              <p className="text-sm text-gray-400 mb-3">投稿の種類を選択（他のユーザーには表示されません）:</p>
              <div className="flex space-x-3">
                <button
                  onClick={() => setPostType('truth')}
                  className={`flex-1 py-3 px-4 rounded-xl text-sm font-semibold transition-all duration-200 ${
                    postType === 'truth'
                      ? 'bg-gradient-to-r from-emerald-500 to-teal-500 text-white shadow-lg shadow-emerald-500/25'
                      : 'bg-gray-700 text-gray-300 hover:bg-gray-600'
                  }`}
                >
                  真実を投稿
                </button>
                <button
                  onClick={() => setPostType('lie')}
                  className={`flex-1 py-3 px-4 rounded-xl text-sm font-semibold transition-all duration-200 ${
                    postType === 'lie'
                      ? 'bg-gradient-to-r from-rose-500 to-red-500 text-white shadow-lg shadow-rose-500/25'
                      : 'bg-gray-700 text-gray-300 hover:bg-gray-600'
                  }`}
                >
                  嘘を投稿
                </button>
              </div>
            </div>
            
            {/* Text Input */}
            <textarea
              value={newPost}
              onChange={(e) => setNewPost(e.target.value)}
              placeholder="何が起こりましたか？真実か嘘か、みんなに推理してもらいましょう..."
              className="w-full p-4 bg-gray-700/50 border border-gray-600/50 rounded-xl resize-none focus:outline-none focus:ring-2 focus:ring-indigo-500 focus:border-transparent text-gray-200 placeholder-gray-400 backdrop-blur-sm"
              rows={4}
              maxLength={280}
            />
            
            <div className="flex items-center justify-between mt-4">
              <span className="text-sm text-gray-400">
                {newPost.length}/280
              </span>
              <button
                onClick={submitPost}
                disabled={!newPost.trim()}
                className={`px-6 py-3 rounded-xl font-semibold transition-all duration-200 flex items-center space-x-2 ${
                  newPost.trim()
                    ? 'bg-gradient-to-r from-indigo-500 to-purple-500 hover:from-indigo-600 hover:to-purple-600 text-white shadow-lg hover:shadow-indigo-500/25'
                    : 'bg-gray-700 text-gray-500 cursor-not-allowed'
                }`}
              >
                <Send size={16} />
                <span>投稿</span>
              </button>
            </div>
          </div>
          
          {/* Tips */}
          <div className="mt-6 bg-gradient-to-r from-indigo-900/30 to-purple-900/30 backdrop-blur-sm border border-indigo-500/20 rounded-2xl p-6">
            <h4 className="font-semibold text-indigo-300 mb-3 flex items-center space-x-2">
              <Eye size={18} />
              <span>投稿のコツ</span>
            </h4>
            <ul className="text-sm text-indigo-200 space-y-2">
              <li>• 日常の出来事や体験談が人気です</li>
              <li>• 真実と嘘のバランスを考えて投稿しましょう</li>
              <li>• 具体的なエピソードほど推理が楽しくなります</li>
              <li>•</li>
            </ul>
          </div>
        </div>
      )}

      {/* Floating Action Button */}
      {activeTab === 'timeline' && (
        <button
          onClick={() => setActiveTab('post')}
          className="fixed bottom-6 right-6 w-16 h-16 bg-gradient-to-r from-indigo-500 to-purple-500 hover:from-indigo-600 hover:to-purple-600 text-white rounded-full shadow-2xl flex items-center justify-center transition-all duration-300 hover:scale-110 hover:shadow-indigo-500/25"
        >
          <Plus size={28} />
        </button>
      )}
      
      {showProfile && (
  <div className="fixed inset-0 bg-black/60 backdrop-blur-sm z-50 flex items-center justify-center p-4">
    <div className="bg-gray-800 rounded-2xl p-6 w-full max-w-sm border border-gray-700">
      <h3 className="text-lg font-bold text-gray-200 mb-4">プロフィール編集</h3>
      <div className="space-y-4">
        <div>
          <label className="block text-sm text-gray-400 mb-2">ユーザー名</label>
          <input
            type="text"
            value={editingUsername}
            onChange={(e) => setEditingUsername(e.target.value)}
            placeholder={currentUser.username}
            className="w-full px-3 py-2 bg-gray-700 border border-gray-600 rounded-lg text-gray-200 placeholder-gray-400 focus:outline-none focus:ring-2 focus:ring-indigo-500"
          />
        </div>
        <div className="flex space-x-3">
          <button
            onClick={handleUpdateProfile}
            className="flex-1 bg-indigo-500 hover:bg-indigo-600 text-white py-2 px-4 rounded-lg font-medium transition-colors"
          >
            更新
          </button>
          <button
            onClick={() => {
              setShowProfile(false);
              setEditingUsername('');
            }}
            className="flex-1 bg-gray-700 hover:bg-gray-600 text-gray-200 py-2 px-4 rounded-lg font-medium transition-colors"
          >
            キャンセル
          </button>
        </div>
      </div>
    </div>
  </div>
)}
    </div>
    
    
  );
};

export default DoubtSNS;

