import { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { ArrowRight, Check, Eye, EyeOff, KeyRound, LockKeyhole, Mail, ShieldCheck, UsersRound } from 'lucide-react';
import Brand from '../components/Brand.jsx';
import { api } from '../lib/api.js';
import { useAuth } from '../state/AuthContext.jsx';

const demoAccounts = [
  { role: 'Resident', email: 'resident@visora.app', icon: UsersRound },
  { role: 'Security', email: 'security@visora.app', icon: ShieldCheck },
  { role: 'Admin', email: 'admin@visora.app', icon: KeyRound },
];

export default function LoginPage({ register = false }) {
  const { authenticate } = useAuth();
  const navigate = useNavigate();
  const [isRegister, setIsRegister] = useState(register);
  const [form, setForm] = useState({ name: '', email: '', password: '', phone: '', unit: '' });
  const [showPassword, setShowPassword] = useState(false);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  const update = (event) => setForm((current) => ({ ...current, [event.target.name]: event.target.value }));
  const submit = async (event) => {
    event.preventDefault();
    setError('');
    if (isRegister && form.password.length < 8) return setError('Use at least 8 characters for your password.');
    setBusy(true);
    try {
      const { token, user } = await api(`/auth/${isRegister ? 'register' : 'login'}`, {
        method: 'POST', body: JSON.stringify(form),
      });
      authenticate({ token, user });
      navigate('/');
    } catch (requestError) {
      setError(requestError.message);
    } finally {
      setBusy(false);
    }
  };
  const quickLogin = async (email) => {
    setError('');
    setBusy(true);
    try {
      const result = await api('/auth/login', { method: 'POST', body: JSON.stringify({ email, password: 'Visora123!' }) });
      authenticate(result);
      navigate('/');
    } catch (requestError) { setError(requestError.message); }
    finally { setBusy(false); }
  };

  return (
    <div className="auth-page">
      <section className="auth-story">
        <div className="auth-story-inner">
          <Brand />
          <div className="auth-story-copy">
            <div className="story-kicker"><span /> A WARMER WELCOME STARTS HERE</div>
            <h1>Good things<br />happen when<br /><span>everyone feels</span><br /><span>at home.</span></h1>
            <p>A thoughtful way to welcome every guest, keep your community connected, and feel a little more at ease.</p>
            <div className="story-people">
              <div className="avatar-stack"><span className="mini-avatar a1">M</span><span className="mini-avatar a2">J</span><span className="mini-avatar a3">S</span><span className="mini-avatar a4">A</span></div>
              <div><strong>Made for communities like yours</strong><small>Residents, security & neighbours — together.</small></div>
            </div>
          </div>
          <div className="story-bottom"><ShieldCheck size={17} /> Private by design <i /> Always community-first</div>
        </div>
        <div className="story-decoration story-circle-one" /><div className="story-decoration story-circle-two" /><div className="story-sparkle">✳</div>
      </section>
      <section className="auth-main">
        <div className="auth-mobile-brand"><Brand /></div>
        <div className="auth-card">
          <div className="auth-kicker"><span className="auth-kicker-dot" /> YOUR COMMUNITY, CONNECTED</div>
          <h2>{isRegister ? 'Make yourself at home.' : 'Welcome back.'}</h2>
          <p className="auth-lede">{isRegister ? 'Create a resident account to get started.' : 'Sign in to your community space.'}</p>

          {!isRegister && (
            <div className="role-tabs" aria-label="Demo account selection">
              {demoAccounts.map(({ role, email, icon: Icon }) => (
                <button key={role} type="button" className={`role-tab ${form.email === email ? 'role-tab-selected' : ''}`} onClick={() => setForm((old) => ({ ...old, email, password: 'Visora123!' }))}>
                  <Icon size={15} />{role}
                </button>
              ))}
            </div>
          )}

          {error && <div className="form-alert" role="alert">{error}</div>}
          <form onSubmit={submit} className="auth-form">
            {isRegister && <label className="field-label">Your name<div className="input-wrap"><UsersRound size={17} /><input name="name" value={form.name} onChange={update} placeholder="e.g. Maya Patel" autoComplete="name" required /></div></label>}
            <label className="field-label">Email address<div className="input-wrap"><Mail size={17} /><input type="email" name="email" value={form.email} onChange={update} placeholder="you@example.com" autoComplete="email" required /></div></label>
            {isRegister && <div className="auth-two-fields"><label className="field-label">Phone number<div className="input-wrap"><input name="phone" value={form.phone} onChange={update} placeholder="555 010 1234" autoComplete="tel" /></div></label><label className="field-label">Home / unit<div className="input-wrap"><input name="unit" value={form.unit} onChange={update} placeholder="e.g. A-204" required /></div></label></div>}
            <label className="field-label">Password<div className="input-wrap"><LockKeyhole size={17} /><input type={showPassword ? 'text' : 'password'} name="password" value={form.password} onChange={update} placeholder={isRegister ? 'At least 8 characters' : 'Enter your password'} autoComplete={isRegister ? 'new-password' : 'current-password'} required minLength={isRegister ? 8 : undefined} /><button type="button" className="password-toggle" onClick={() => setShowPassword(!showPassword)} aria-label={showPassword ? 'Hide password' : 'Show password'}>{showPassword ? <EyeOff size={17} /> : <Eye size={17} />}</button></div></label>
            {!isRegister && <div className="auth-inline-note"><span><Check size={14} /> Secure, private access</span><span>Need help? Contact your community admin.</span></div>}
            <button type="submit" className="auth-submit" disabled={busy}>{busy ? 'One moment…' : isRegister ? 'Create my account' : 'Sign in to Visora'} {!busy && <ArrowRight size={17} />}</button>
          </form>

          {!isRegister && <div className="demo-hint"><span className="demo-hint-icon"><KeyRound size={15} /></span><span><strong>Demo password</strong> <code>Visora123!</code></span><small>Choose a role above</small></div>}
          <div className="auth-switch">{isRegister ? 'Already part of the community?' : 'New to the community?'} <Link to={isRegister ? '/login' : '/register'} onClick={() => { setIsRegister(!isRegister); setError(''); }}>{isRegister ? 'Sign in' : 'Create an account'}</Link></div>
        </div>
        <div className="auth-footnote"><span><LockKeyhole size={13} /> Your community information stays private.</span><span>© 2026 Visora</span></div>
      </section>
    </div>
  );
}
