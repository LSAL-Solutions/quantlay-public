import stylesheet from './typography.css';

// Font faces are document scoped; a declaration inside a shadow root is not
// enough in Safari. Register the same local assets once for all HTML surfaces.
export function applyTypography(host, variables = {}) {
  if (!document.head.querySelector('style[data-quantlay="type-faces"]')) {
    const style = document.createElement('style');
    style.dataset.quantlay = 'type-faces';
    style.textContent = (stylesheet.match(/@font-face\s*\{[^}]*\}/g) ?? []).join('\n');
    document.head.append(style);
  }
  for (const [key, value] of Object.entries(variables)) {
    if (key.startsWith('--ql-type-')) host.style.setProperty(key, String(value));
  }
}
