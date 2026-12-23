import { useEffect, useState } from 'react';
import { ContactRound, Search, ShieldCheck, Trash2, UsersRound } from 'lucide-react';
import { api } from '../lib/api.js';
import { useAuth } from '../state/AuthContext.jsx';

const roleLabel = { admin: 'Administrator', security: 'Security team', resident: 'Resident' };
const roleClass = { admin: 'role-admin', security: 'role-security', resident: 'role-resident' };
function initials(name = '') { return name.split(/\s+/).slice(0, 2).map((part) => part[0]).join('').toUpperCase(); }

export default function TeamPage() {
  const { user: currentUser } = useAuth();
  const [users, setUsers] = useState([]);
  const [search, setSearch] = useState('');
  const [error, setError] = useState('');
  const [busyId, setBusyId] = useState('');
  const load = () => {
    setError('');
    return api('/users').then(({ users: list }) => setUsers(list)).catch((requestError) => setError(requestError.message));
  };
  useEffect(() => { load(); }, []);
  const updateRole = async (person, role) => {
    setBusyId(person._id);
    try {
      const { user } = await api(`/users/${person._id}/role`, { method: 'PATCH', body: JSON.stringify({ role }) });
      setUsers((list) => list.map((item) => item._id === user._id ? user : item));
    } catch (requestError) { setError(requestError.message); }
    finally { setBusyId(''); }
  };
  const remove = async (person) => {
    if (!window.confirm(`Remove ${person.name} from this community?`)) return;
    try { await api(`/users/${person._id}`, { method: 'DELETE' }); setUsers((list) => list.filter((item) => item._id !== person._id)); }
    catch (requestError) { setError(requestError.message); }
  };
  const filtered = users.filter((person) => `${person.name} ${person.email} ${person.unit} ${person.role}`.toLowerCase().includes(search.toLowerCase()));
  const counts = { residents: users.filter((person) => person.role === 'resident').length, security: users.filter((person) => person.role === 'security').length, admins: users.filter((person) => person.role === 'admin').length };
  return (
    <div className="team-page">
      <div className="team-welcome panel"><div className="team-welcome-icon"><ContactRound size={23} /></div><div><h2>It takes a community.</h2><p>From neighbours to the team at your gate, everyone has a part to play.</p></div><span className="team-welcome-number">{users.length}<small>COMMUNITY MEMBERS</small></span></div>
      {error && <div className="inline-error">{error}<button onClick={load}>Try again</button></div>}
      <div className="team-stats"><div className="panel team-stat"><span className="team-stat-icon team-stat-purple"><UsersRound size={18} /></span><div><strong>{counts.residents}</strong><small>Residents</small></div></div><div className="panel team-stat"><span className="team-stat-icon team-stat-blue"><ShieldCheck size={18} /></span><div><strong>{counts.security}</strong><small>Security team</small></div></div><div className="panel team-stat"><span className="team-stat-icon team-stat-green"><ContactRound size={18} /></span><div><strong>{counts.admins}</strong><small>Administrators</small></div></div></div>
      <section className="panel team-list-panel"><div className="team-list-header"><div><div className="panel-eyebrow">YOUR COMMUNITY</div><h2>People & permissions</h2></div><div className="team-search"><Search size={16} /><input placeholder="Find a community member…" value={search} onChange={(event) => setSearch(event.target.value)} /></div></div><div className="recent-table-wrap"><table className="table recent-table team-table"><thead><tr><th>COMMUNITY MEMBER</th><th>ROLE</th><th>UNIT</th><th>MEMBER SINCE</th><th /></tr></thead><tbody>            {filtered.map((person, index) => <tr key={person._id}><td><div className="visitor-person"><div className={`avatar visitor-avatar av-${(index % 4) + 1}`}>{initials(person.name)}</div><div><strong>{person.name}{person._id === currentUser?._id && <span className="you-tag">YOU</span>}</strong><small>{person.email}</small></div></div></td><td><span className={`role-badge ${roleClass[person.role]}`}><i />{roleLabel[person.role]}</span></td><td><span className="unit-tag">{person.unit || '—'}</span></td><td className="date-cell">{new Intl.DateTimeFormat('en', { month: 'short', year: 'numeric' }).format(new Date(person.createdAt))}</td><td><div className="team-row-actions"><select aria-label={`Set ${person.name}'s role`} value={person.role} onChange={(event) => updateRole(person, event.target.value)} disabled={busyId === person._id || person._id === currentUser?._id} className="role-select"><option value="resident">Resident</option><option value="security">Security</option><option value="admin">Admin</option></select><button className="row-menu-button row-delete" aria-label={`Remove ${person.name}`} onClick={() => remove(person)} disabled={person._id === currentUser?._id} title={person._id === currentUser?._id ? 'You cannot remove your own account' : `Remove ${person.name}`}><Trash2 size={16} /></button></div></td></tr>)}{filtered.length === 0 && <tr><td colSpan="5"><div className="empty-table">No community members match your search.</div></td></tr>}</tbody></table></div><div className="team-footer-note"><ShieldCheck size={15} /> New sign-ups join as residents. You can update access anytime.</div></section>
    </div>
  );
}
