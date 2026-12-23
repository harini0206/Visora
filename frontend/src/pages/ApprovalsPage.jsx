import { useEffect, useState } from 'react';
import { Check, CheckCheck, Clock3, DoorOpen, X } from 'lucide-react';
import { api } from '../lib/api.js';
import StatusBadge from '../components/StatusBadge.jsx';

export default function ApprovalsPage() {
  const [visitors, setVisitors] = useState([]);
  const [error, setError] = useState('');
  const [busyId, setBusyId] = useState('');
  const [showHistory, setShowHistory] = useState(false);
  const load = () => {
    setError('');
    return api('/visitors').then(({ visitors: list }) => setVisitors(list)).catch((requestError) => setError(requestError.message));
  };
  useEffect(() => { load(); }, []);
  const decide = async (visitor, action, status) => {
    setBusyId(visitor._id);
    setError('');
    try {
      const result = await api(`/visitors/${visitor._id}/status`, { method: 'PATCH', body: JSON.stringify({ action, status }) });
      setVisitors((list) => list.map((item) => item._id === visitor._id ? result.visitor : item));
    } catch (requestError) { setError(requestError.message); }
    finally { setBusyId(''); }
  };
  const pending = visitors.filter((visitor) => visitor.status === 'pending');
  const history = visitors.filter((visitor) => visitor.status !== 'pending');
  const display = showHistory ? history : pending;
  return (
    <div className="approvals-page">
      <div className="approval-summary"><div className="approval-summary-icon"><Clock3 size={21} /></div><div><strong>{pending.length} {pending.length === 1 ? 'guest is' : 'guests are'} waiting for you.</strong><p>A quick yes or no helps your community give them a lovely welcome.</p></div><span className="approval-summary-count">{pending.length.toString().padStart(2, '0')}<small>TO REVIEW</small></span></div>
      {error && <div className="inline-error">{error}<button onClick={load}>Try again</button></div>}
      <div className="approval-list-heading"><div><div className="panel-eyebrow">{showHistory ? 'VISITOR HISTORY' : 'NEEDS YOUR ATTENTION'}</div><h2>{showHistory ? 'Previous requests' : 'A little hello is on its way.'}</h2></div><button className="btn-soft" onClick={() => setShowHistory(!showHistory)}>{showHistory ? 'Back to pending' : `View history (${history.length})`}</button></div>
      <div className="approval-cards">
        {display.map((visitor) => <article className="panel approval-card" key={visitor._id}>
          <div className={`approval-avatar av-${(visitor.name.charCodeAt(0) % 4) + 1}`}>{visitor.name.split(/\s+/).slice(0, 2).map((part) => part[0]).join('').toUpperCase()}</div>
          <div className="approval-detail"><div className="approval-name-row"><h3>{visitor.name}</h3><StatusBadge status={visitor.status} /></div><p>{visitor.purpose}<span className="approval-dot">·</span><span className="unit-tag">{visitor.unit}</span></p><div className="approval-time"><Clock3 size={14} /> Expected {new Intl.DateTimeFormat('en', { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' }).format(new Date(visitor.scheduledAt))}<span>·</span>{visitor.phone}</div></div>
          {visitor.status === 'pending' && <div className="approval-actions"><button disabled={busyId === visitor._id} className="approval-decline" onClick={() => decide(visitor, 'reject', 'rejected')}><X size={16} /> Not today</button><button disabled={busyId === visitor._id} className="approval-accept" onClick={() => decide(visitor, 'approve', 'approved')}><Check size={17} /> Welcome them</button></div>}
          {visitor.status === 'approved' && <div className="approved-note"><CheckCheck size={16} /> They’re on the guest list</div>}
          {visitor.status === 'checked-in' && <div className="approved-note"><DoorOpen size={16} /> They’re here now</div>}
        </article>)}
        {display.length === 0 && <div className="panel empty-approvals"><span className="empty-icon"><CheckCheck size={23} /></span><h3>{showHistory ? 'No past requests just yet.' : 'All caught up.'}</h3><p>{showHistory ? 'Your visitor decisions will appear here.' : 'No one is waiting for approval. Enjoy a little breathing room.'}</p></div>}
      </div>
      {!showHistory && <div className="approval-reassurance"><span>✦</span> Every visitor is checked in by your community’s security team.</div>}
    </div>
  );
}
