// No inline script, so the page works under "Content-Security-Policy: default-src 'self'".
async function load() {
  const res = await fetch('/api/users');
  const list = document.getElementById('users');
  list.replaceChildren(...(await res.json()).map(u => {
    const li = document.createElement('li');
    li.textContent = `${u.name} <${u.email}>`;   // textContent: no HTML injection
    return li;
  }));
}
document.getElementById('f').addEventListener('submit', async e => {
  e.preventDefault();
  const data = Object.fromEntries(new FormData(e.target));
  const res = await fetch('/api/users', {method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(data)});
  document.getElementById('msg').textContent = res.ok ? 'Registered.' : (await res.json()).error;
  if (res.ok) { e.target.reset(); load(); }
});
load();
