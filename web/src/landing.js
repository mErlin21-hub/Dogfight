const lightbox = document.getElementById('lightbox');
const lightboxImg = document.getElementById('lightbox-img');
const lightboxCap = document.getElementById('lightbox-caption');

if (lightbox && lightboxImg && lightboxCap) {
  for (const btn of document.querySelectorAll('.shot-trigger')) {
    btn.addEventListener('click', () => {
      const img = btn.querySelector('img');
      if (!img) return;
      lightboxImg.src = img.currentSrc || img.src;
      lightboxImg.alt = img.alt;
      lightboxCap.textContent = btn.dataset.caption || img.alt;
      if (typeof lightbox.showModal === 'function') lightbox.showModal();
    });
  }

  // Fallback light-dismiss for browsers without dialog closedby="any"
  lightbox.addEventListener('click', (ev) => {
    if (ev.target === lightbox) lightbox.close();
  });
}
