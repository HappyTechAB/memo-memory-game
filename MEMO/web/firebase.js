// firebase.js – all Firebase interaction for Memo multiplayer
// Exposes window.FB with async functions for the app to call.

const FB_CONFIG = {
  apiKey: "AIzaSyD_Y65DaiMNQ1ohd1CqfQxw9KbmqtjZ998",
  authDomain: "memo-d8bbf.firebaseapp.com",
  databaseURL: "https://memo-d8bbf-default-rtdb.europe-west1.firebasedatabase.app",
  projectId: "memo-d8bbf",
  storageBucket: "memo-d8bbf.firebasestorage.app",
  messagingSenderId: "947749044903",
  appId: "1:947749044903:web:83e3183e60c8fe5c40d182"
};

firebase.initializeApp(FB_CONFIG);
const db = firebase.database();

const CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
function genCode() {
  return Array.from({length: 4}, () => CHARS[Math.random() * 32 | 0]).join('');
}
// Firebase converts arrays to objects ({0:x,1:y}). Always normalize before use.
function toArr(val) {
  if (!val) return [];
  if (Array.isArray(val)) return val;
  return Object.values(val);
}

window.FB = {

  async createRoom(profile, n, mode) {
    // Returns the 4-char room code (without "MEMO-" prefix)
    let code, snap;
    do {
      code = genCode();
      snap = await db.ref(`rooms/${code}`).once('value');
    } while (snap.exists()); // retry on collision

    await db.ref(`rooms/${code}`).set({
      status: 'lobby',
      mode,
      n,
      turn: 0,
      flipped: [],
      createdAt: firebase.database.ServerValue.TIMESTAMP,
      cards: [],
      players: [{ ...profile, pairs: 0, used: 0, out: false, online: true }]
    });
    return code;
  },

  async joinRoom(code, profile) {
    // Returns { playerIndex, room } or throws with a user-readable message
    const ref = db.ref(`rooms/${code}`);
    const snap = await ref.once('value');
    if (!snap.exists()) throw new Error('Room not found. Check the code and try again.');
    const room = snap.val();
    if (room.status !== 'lobby') throw new Error('This game has already started.');
    const players = toArr(room.players);
    if (players.length >= room.n) throw new Error('This room is full.');
    const playerIndex = players.length;
    await ref.child(`players/${playerIndex}`).set(
      { ...profile, pairs: 0, used: 0, out: false, online: true }
    );
    return { playerIndex, room: { ...room, players: [...players, profile] } };
  },

  listenRoom(code, cb) {
    // Subscribes to all room changes. cb(room) called on every change.
    // Returns an unsubscribe function.
    const ref = db.ref(`rooms/${code}`);
    const handler = snap => {
      const room = snap.val();
      if (room) {
        room.players = toArr(room.players);
        room.cards   = toArr(room.cards);
        room.flipped = toArr(room.flipped);
      }
      cb(room);
    };
    ref.on('value', handler);
    return () => ref.off('value', handler);
  },

  async setOnline(code, playerIndex, online) {
    await db.ref(`rooms/${code}/players/${playerIndex}/online`).set(online);
  },

  async startGame(code, iconOrder) {
    // iconOrder: array of icon-key strings, length = 2 × pairs, pre-shuffled
    await db.ref(`rooms/${code}`).update({
      status: 'playing',
      cards: iconOrder.map(icon => ({ icon, matched: false })),
      turn: 0,
      flipped: []
    });
  },

  async writeFlip(code, cardIdx) {
    // Only the current player calls this.
    // Appends cardIdx to flipped (max 2).
    const ref = db.ref(`rooms/${code}/flipped`);
    const snap = await ref.once('value');
    const current = toArr(snap.val());
    if (current.length < 2 && !current.includes(cardIdx)) {
      await ref.set([...current, cardIdx]);
    }
  },

  async writeMatch(code, flippedIdxs, mp) {
    const P = mp.players[mp.cur];
    P.pairs++;
    const updates = {};
    updates['flipped'] = [];
    flippedIdxs.forEach(i => { updates[`cards/${i}/matched`] = true; });
    updates[`players/${mp.cur}/pairs`] = P.pairs;
    updates[`players/${mp.cur}/used`] = P.used;
    // Turn stays the same on a match (same player continues)
    await db.ref(`rooms/${code}`).update(updates);
    // Check if all pairs found
    const snap = await db.ref(`rooms/${code}/cards`).once('value');
    const cards = toArr(snap.val());
    if (cards.every(c => c.matched)) {
      await this.writeGameOver(code, mp.players);
    }
  },

  async writeMiss(code, flippedIdxs, mp, outNow) {
    const cur = mp.cur;
    const P = mp.players[cur];
    if (outNow) P.out = true;
    // Find next non-out player
    const n = mp.players.length;
    let next = cur;
    for (let k = 1; k <= n; k++) {
      const j = (cur + k) % n;
      if (!mp.players[j].out) { next = j; break; }
    }
    const allOut = mp.players.every(p => p.out);
    const updates = {};
    updates['flipped'] = [];
    updates[`players/${cur}/used`] = P.used;
    if (outNow) updates[`players/${cur}/out`] = true;
    updates['turn'] = next;
    await db.ref(`rooms/${code}`).update(updates);
    if (allOut) await this.writeGameOver(code, mp.players);
  },

  async writeGameOver(code, players) {
    await db.ref(`rooms/${code}`).update({ status: 'done', players });
    setTimeout(() => db.ref(`rooms/${code}`).remove(), 30000);
  },

  async registerDisconnect(code, playerIndex) {
    const ref = db.ref(`rooms/${code}/players/${playerIndex}/online`);
    await ref.onDisconnect().set(false);
    await ref.set(true);
  },

  async reconnect(code, playerIndex) {
    const ref = db.ref(`rooms/${code}/players/${playerIndex}/online`);
    ref.onDisconnect().cancel();
    await ref.set(true);
  },

}; // end window.FB
