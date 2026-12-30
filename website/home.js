// On a wide window the screens share one place beside the story and change as you read.
// Without this file, or on a phone, each screen simply sits under its own step.
const steps = [...document.querySelectorAll('.step')], story = document.querySelector('.story');
const roomy = matchMedia('(min-width: 1000px) and (min-height: 620px)');

const stage = document.createElement('div');
stage.className = 'stage';
const panel = stage.appendChild(document.createElement('div'));
const screens = steps.map((step) => panel.appendChild(step.querySelector('.screen').cloneNode(true)));
story.append(stage);

function show(now) {
  panel.className = steps[now].classList[1];
  screens.forEach((el, i) => {
    el.classList.toggle('on', i === now);
    el.setAttribute('aria-hidden', String(i !== now));
    // The next screen is ready before it's needed
    if (Math.abs(i - now) < 2 && roomy.matches) el.querySelector('img').loading = 'eager';
  });
}

const seen = new IntersectionObserver((entries) => {
  for (const entry of entries) if (entry.isIntersecting) show(steps.indexOf(entry.target));
}, { rootMargin: '-50% 0px -50% 0px' });

function fit() {
  story.classList.toggle('side', roomy.matches);
  seen.disconnect();
  if (roomy.matches) steps.forEach((step) => seen.observe(step));
}
show(0);
roomy.addEventListener('change', fit);
fit();
