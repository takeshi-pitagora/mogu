import { useEffect, useLayoutEffect, useRef } from 'react';

// =============================================================
// 右へスワイプして前の画面に戻る（iPhone の「戻る」と同じ動き）
//   指に合わせて画面が右へずれ、離したときに
//   ・画面の幅の 30% より右まで動かした
//   ・または勢いよく払った
//   なら右へ抜けて閉じる。そうでなければ元に戻る。
//
//   縦に動かしたとき・左へ動かしたときは何もしない（縦のスクロールを邪魔しない）。
//   スクロールする所には touch-action: pan-y を付けておくこと
//   （横の動きをブラウザに取られないようにするため）。
//
//   shouldStart(e) が false を返す所から始めた指は使わない
//   （写真を横に送る所など、横スワイプをほかで使っている場所のため）
// =============================================================

const START = 10; // これだけ動いたら、縦か横かを決める（px）
const CLOSE_RATIO = 0.3;
const FLICK = 0.5; // px/ms
const OUT_MS = 220;

export const SWIPE_BACK_EDGE = 24; // 画面の左端から始めた指は、どこでも戻る

// ready：画面の中身がまだ出ていない（読み込み中など）ときは false にしておく。
//   true になった時点で、指の見張りを付け直す
export function useSwipeBack(ref, { onClose, shouldStart, disabled = false, ready = true }) {
  const live = useRef({ onClose, shouldStart, disabled });
  useLayoutEffect(() => {
    live.current = { onClose, shouldStart, disabled };
  });

  useEffect(() => {
    const el = ref.current;
    if (!el || !ready) return undefined;
    let g = null;
    let timer = 0;

    const reset = () => {
      el.style.transition = `transform ${OUT_MS}ms ease-out`;
      el.style.transform = '';
      clearTimeout(timer);
      timer = setTimeout(() => {
        el.style.transition = '';
      }, OUT_MS);
    };

    const down = (e) => {
      if (live.current.disabled) return;
      if (e.pointerType === 'mouse' && e.button !== 0) return;
      if (live.current.shouldStart && !live.current.shouldStart(e)) return;
      g = { id: e.pointerId, x: e.clientX, y: e.clientY, active: false, dx: 0, lastX: e.clientX, lastT: e.timeStamp, v: 0 };
    };

    const move = (e) => {
      if (!g || e.pointerId !== g.id) return;
      const dx = e.clientX - g.x;
      const dy = e.clientY - g.y;
      if (!g.active) {
        if (Math.abs(dx) < START && Math.abs(dy) < START) return;
        // 縦か左へ動いたなら、この指は使わない
        if (dx <= 0 || Math.abs(dy) >= Math.abs(dx)) {
          g = null;
          return;
        }
        g.active = true;
        el.style.transition = 'none';
        try {
          el.setPointerCapture(e.pointerId);
        } catch {
          /* 取れなくても動く */
        }
      }
      const dt = e.timeStamp - g.lastT;
      if (dt > 0) g.v = (e.clientX - g.lastX) / dt;
      g.lastX = e.clientX;
      g.lastT = e.timeStamp;
      g.dx = Math.max(0, dx);
      el.style.transform = `translate3d(${g.dx}px,0,0)`;
    };

    const up = (e) => {
      if (!g || e.pointerId !== g.id) return;
      const done = g;
      g = null;
      if (!done.active) return;
      const w = el.offsetWidth || window.innerWidth;
      const close = done.dx > w * CLOSE_RATIO || (done.v > FLICK && done.dx > 40);
      if (!close) {
        reset();
        return;
      }
      el.style.transition = `transform ${OUT_MS}ms ease-out`;
      el.style.transform = `translate3d(${w}px,0,0)`;
      clearTimeout(timer);
      timer = setTimeout(() => live.current.onClose?.(), OUT_MS);
    };

    const cancel = (e) => {
      if (!g || e.pointerId !== g.id) return;
      const was = g.active;
      g = null;
      if (was) reset();
    };

    // 動かしたあとに指を離した所のボタンが押されないようにする
    let swallow = false;
    const markSwallow = () => {
      swallow = true;
      setTimeout(() => {
        swallow = false;
      }, 0);
    };
    const upCapture = (e) => {
      if (g && g.active && e.pointerId === g.id) markSwallow();
    };
    const click = (e) => {
      if (swallow) {
        e.stopPropagation();
        e.preventDefault();
      }
    };

    el.addEventListener('pointerdown', down);
    el.addEventListener('pointermove', move);
    el.addEventListener('pointerup', upCapture, true);
    el.addEventListener('pointerup', up);
    el.addEventListener('pointercancel', cancel);
    el.addEventListener('click', click, true);
    return () => {
      clearTimeout(timer);
      el.removeEventListener('pointerdown', down);
      el.removeEventListener('pointermove', move);
      el.removeEventListener('pointerup', upCapture, true);
      el.removeEventListener('pointerup', up);
      el.removeEventListener('pointercancel', cancel);
      el.removeEventListener('click', click, true);
    };
  }, [ref, ready]);
}

// 指を置いた所が「横にスクロールできて、まだ先頭ではない」場所の中か。
//   その中で右へ動かすのは、ふつうの横スクロール（戻るのではない）
export function inScrolledRow(target, root) {
  for (let n = target; n && n !== root; n = n.parentElement) {
    if (n.scrollWidth > n.clientWidth + 1) {
      const ox = getComputedStyle(n).overflowX;
      if ((ox === 'auto' || ox === 'scroll') && n.scrollLeft > 0) return true;
    }
  }
  return false;
}
