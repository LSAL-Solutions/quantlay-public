import {applyTypography} from './typography_bridge.js';
import * as L from 'leaflet';
import css from 'leaflet/dist/leaflet.css';

// Leaflet's own stylesheet, injected once so the bundle stays self-contained.
let styled = false;
function ensureStyles() {
  if (styled || typeof document === 'undefined') return;
  const style = document.createElement('style');
  style.setAttribute('data-quantlay', 'leaflet');
  style.textContent = css + `
    .quantlay-venue-map, .quantlay-venue-map .leaflet-tooltip, .quantlay-venue-map .leaflet-popup-content {
      font-family:var(--ql-type-body-family); font-size:var(--ql-type-body-size);
      font-weight:var(--ql-type-body-weight); line-height:var(--ql-type-body-height);
      font-variant-numeric:tabular-nums lining-nums;
    }`;
  document.head.appendChild(style);
  styled = true;
}

const maps = new Map();
let created = 0;

/// A dot, a short glyph, or an image, matching the geo-map marker contract.
function markerIcon(marker, palette) {
  const icon = marker.icon || { kind: 'dot' };
  if (icon.kind === 'image' && icon.url) {
    return L.icon({
      iconUrl: icon.url,
      iconSize: [icon.size || 24, icon.size || 24],
      className: 'quantlay-marker-image',
    });
  }
  if (icon.kind === 'glyph') {
    return L.divIcon({
      className: 'quantlay-marker',
      html: `<span style="display:inline-block;padding:2px 6px;border-radius:6px;
        font:var(--ql-type-metadata-weight) var(--ql-type-metadata-size)/var(--ql-type-metadata-height) var(--ql-type-metadata-family);
        background:${icon.background || palette.surface};
        color:${palette.onSurface};
        border:1px solid ${palette.outline};">${escapeHtml(icon.text || '')}</span>`,
      iconSize: null,
    });
  }
  const color = icon.color || palette.onSurface;
  const border = icon.border || palette.surface;
  return L.divIcon({
    className: 'quantlay-marker',
    html: `<span style="display:block;width:12px;height:12px;border-radius:50%;
      background:${color};border:2px solid ${border};
      box-shadow:0 0 0 1px ${palette.outline};"></span>`,
    iconSize: [12, 12],
    iconAnchor: [6, 6],
  });
}

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (c) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  }[c]));
}

function apply(view, state) {
  const { map, layers } = view;
  map.getContainer().classList.add("quantlay-venue-map");
  applyTypography(map.getContainer(), state.typography);
  layers.clearLayers();
  const palette = state.palette || {};
  const points = [];
  for (const route of state.routes || []) {
    const line = L.polyline(route.points.map((p) => [p[0], p[1]]), {
      color: route.color || palette.route || '#888',
      weight: Math.min(12, Math.max(1, route.weight ?? 2)),
      opacity: route.opacity ?? 1,
      dashArray: route.dashArray ? route.dashArray.join(' ') : undefined,
      interactive: Boolean(route.label || route.description),
    });
    if (route.label || route.description) {
      line.bindTooltip(route.description || route.label);
      line.on('click', () => view.onRoute(route.id));
    }
    line.addTo(layers);
    for (const p of route.points) points.push([p[0], p[1]]);
  }
  for (const marker of state.markers || []) {
    const pin = L.marker([marker.lat, marker.lng], {
      icon: markerIcon(marker, palette),
      title: marker.label,
      alt: marker.label,
      keyboard: true,
    });
    const text = marker.description
      ? `<strong>${escapeHtml(marker.label)}</strong><br>${escapeHtml(marker.description)}`
      : `<strong>${escapeHtml(marker.label)}</strong>`;
    if (marker.tooltip !== false) pin.bindTooltip(text, { direction: 'top' });
    pin.bindPopup(text);
    pin.on('click', () => view.onMarker(marker.id));
    pin.addTo(layers);
    points.push([marker.lat, marker.lng]);
  }
  const viewport = state.viewport || {};
  if (viewport.center) {
    map.setView(viewport.center, viewport.zoom ?? 9, { animate: false });
  } else if (points.length) {
    map.fitBounds(L.latLngBounds(points).pad(viewport.padding ?? 0.25), {
      animate: false,
    });
  } else {
    map.setView([39.5, -98.35], 3, { animate: false });
  }
  if (state.showZoomControl === false) {
    if (view.zoom) {
      map.removeControl(view.zoom);
      view.zoom = null;
    }
  } else if (!view.zoom) {
    view.zoom = L.control.zoom({ position: 'topright' });
    map.addControl(view.zoom);
  }
}

export function mount(element, stateText, onMarker, onRoute, onError) {
  ensureStyles();
  const id = ++created;
  try {
    const state = JSON.parse(stateText);
    // Set properties rather than cssText: the host carries the platform
    // view's own positioning, which must survive.
    element.style.width = '100%';
    element.style.height = '100%';
    element.style.overflow = 'hidden';
    if (!element.style.position) element.style.position = 'relative';
    const map = L.map(element, {
      zoomControl: false,
      attributionControl: true,
      scrollWheelZoom: false,
      keyboard: true,
    });
    const tiles = state.tileUrl ||
      'https://{s}.basemaps.cartocdn.com/{theme}_all/{z}/{x}/{y}{r}.png';
    L.tileLayer(tiles.replace('{theme}', state.dark ? 'dark' : 'light'), {
      attribution:
        '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors &copy; <a href="https://carto.com/attributions">CARTO</a>',
      maxZoom: 18,
      crossOrigin: true,
    }).addTo(map);
    const view = {
      id,
      map,
      layers: L.layerGroup().addTo(map),
      zoom: null,
      onMarker: (markerId) => onMarker(markerId),
      onRoute: (routeId) => onRoute(routeId),
    };
    apply(view, state);
    maps.set(id, view);
    return {
      update(next) {
        try {
          apply(view, JSON.parse(next));
        } catch (error) {
          onError(String(error));
        }
      },
      resize() {
        map.invalidateSize(false);
      },
      dispose() {
        maps.delete(id);
        map.remove();
      },
    };
  } catch (error) {
    onError(String(error));
    return {
      update() {},
      resize() {},
      dispose() {},
    };
  }
}

if (typeof window !== 'undefined') {
  window.quantlayVenueMap = { mount };
}
