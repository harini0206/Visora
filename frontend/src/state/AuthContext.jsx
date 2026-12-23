import { createContext, useContext, useEffect, useMemo, useState } from 'react';
import { api } from '../lib/api.js';

const AuthContext = createContext(null);

export function AuthProvider({ children }) {
  const [user, setUser] = useState(() => {
    try { return JSON.parse(localStorage.getItem('visora-user') || 'null'); }
    catch { return null; }
  });
  const [loading, setLoading] = useState(Boolean(localStorage.getItem('visora-token')));

  useEffect(() => {
    const clearSession = () => {
      localStorage.removeItem('visora-token');
      localStorage.removeItem('visora-user');
      setUser(null);
      setLoading(false);
    };
    window.addEventListener('visora:unauthorized', clearSession);
    if (localStorage.getItem('visora-token')) {
      api('/auth/me').then(({ user: current }) => {
        localStorage.setItem('visora-user', JSON.stringify(current));
        setUser(current);
      }).catch(clearSession).finally(() => setLoading(false));
    }
    return () => window.removeEventListener('visora:unauthorized', clearSession);
  }, []);

  const authenticate = (result) => {
    localStorage.setItem('visora-token', result.token);
    localStorage.setItem('visora-user', JSON.stringify(result.user));
    setUser(result.user);
  };
  const signOut = () => {
    localStorage.removeItem('visora-token');
    localStorage.removeItem('visora-user');
    setUser(null);
  };
  const value = useMemo(() => ({ user, loading, authenticate, signOut }), [user, loading]);
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export const useAuth = () => useContext(AuthContext);
