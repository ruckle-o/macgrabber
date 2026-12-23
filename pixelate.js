// Pixelates the words "private bits" the way the app does: draw small, scale up.
const target = document.querySelector('.demo-pixels');
const canvas = document.createElement('canvas');
canvas.setAttribute('aria-hidden', 'true');

function pixelate() {
  const { width, height } = target.getBoundingClientRect();
  const style = getComputedStyle(target);
  const size = parseFloat(style.fontSize);
  const block = size / 6;
  canvas.width = Math.round(width / block);
  canvas.height = Math.round(height / block);
  const ctx = canvas.getContext('2d');
  ctx.scale(canvas.width / width, canvas.height / height);
  ctx.fillStyle = '#5a1f96';
  ctx.fillRect(0, 0, width, height);
  ctx.fillStyle = '#ff8fd6';
  ctx.font = `${style.fontWeight} ${size}px ${style.fontFamily}`;
  ctx.letterSpacing = style.letterSpacing;
  ctx.textBaseline = 'middle';
  ctx.fillText(target.firstChild.data, parseFloat(style.paddingLeft), height / 2);
}

target.append(canvas);
target.classList.add('ready');
pixelate();
addEventListener('resize', pixelate);
