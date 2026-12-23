const API_URL = import.meta.env.VITE_API_URL || 'http://localhost:5000/api';

export async function api(path, options = {}) {
  const token = localStorage.getItem('visora-token');
  const response = await fetch(`${API_URL}${path}`, {
    ...options,
    headers: {
      ...(options.body ? { 'Content-Type': 'application/json' } : {}),
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...options.headers,
    },
  });
  const payload = await response.json().catch(() => ({}));
  if (!response.ok) {
    if (response.status === 401 && token) {
      localStorage.removeItem('visora-token');
      localStorage.removeItem('visora-user');
      window.dispatchEvent(new Event('visora:unauthorized'));
    }
    throw new Error(payload.message || 'Something went wrong. Please try again.');
  }
  return payload;
}

export const json = (body) => ({ method: 'POST', body: JSON.stringify(body) });
