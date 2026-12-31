// The Copy button next to the MCP server's address
const button = document.getElementById('copy'), address = document.getElementById('address');
button.addEventListener('click', async () => {
  try { await navigator.clipboard.writeText(address.textContent); button.textContent = 'Copied'; }
  catch { getSelection().selectAllChildren(address); }
});
