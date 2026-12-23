import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { CalendarDays, Download, Ellipsis, Search, UserRoundPlus, X } from 'lucide-react';
import { api } from '../lib/api.js';
import { useAuth } from '../state/AuthContext.jsx';
import StatusBadge from '../components/StatusBadge.jsx';

const filters = ['all', 'pending', 'approved', 'checked-in', 'checked-out', 'rejected'];
const filterLabel = { all: 'Everyone', pending: 'Awaiting', approved: 'Expected', 'checked-in': 'On property', 'checked-out': 'Checked out', rejected: 'Declined' };
const escapeCsv = (value) => `"${String(value ?? '').replace(/"/g, '""')}"`;

function downloadCsv(visitors) {
  const rows = [['Visitor', 'Phone', 'Resident', 'Unit', 'Purpose', 'Vehicle', 'Status', 'Visit date'], ...visitors.map((visitor) => [
    visitor.name, visitor.phone, visitor.resident?.name, visitor.unit, visitor.purpose, visitor.vehicle, visitor.status, new Date(visitor.scheduledAt).toLocaleString(),
  ])];
  const blob = new Blob([rows.map((row) => row.map(escapeCsv).join(',')).join('\r\n')], { type: 'text/csv;charset=utf-8;' });
  const link = document.createElement('a');
  link.href = URL.createObjectURL(blob);
  link.download = `visora-visitors-${new Date().toISOString().slice(0, 10)}.csv`;
  link.click();
  URL.revokeObjectURL(link.href);
}

export default function VisitorsPage() {
  const [visitors, setVisitors] = useState([]);
  const [status, setStatus] = useState('all');
  const [search, setSearch] = useState('');
  const [from, setFrom] = useState('');
  const [to, setTo] = useState('');
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const { user } = useAuth();
  const canManage = ['admin', 'security'].includes(user?.role);
  const loadVisitors = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const params = new URLSearchParams({ status, search, from, to });
      const result = await api(`/visitors?${params}`);
      setVisitors(result.visitors);
    } catch (requestError) { setError(requestError.message); }
    finally { setLoading(false); }
  }, [status, search, from, to]);

  useEffect(() => {
    const timer = setTimeout(loadVisitors, 220);
    return () => clearTimeout(timer);
  }, [loadVisitors]);

  const remove = async (id) => {
    if (!window.confirm('Delete this visitor record? This cannot be undone.')) return;
    try { await api(`/visitors/${id}`, { method: 'DELETE' }); setVisitors((list) => list.filter((visitor) => visitor._id !== id)); }
    catch (requestError) { setError(requestError.message); }
  };
  const updateStatus = async (visitor, action, nextStatus) => {
    try {
      const result = await api(`/visitors/${visitor._id}/status`, { method: 'PATCH', body: JSON.stringify({ action, status: nextStatus }) });
      setVisitors((list) => list.map((item) => item._id === visitor._id ? result.visitor : item));
    } catch (requestError) { setError(requestError.message); }
  };

  return (
    <div className="visitors-page">
      <div className="list-intro-row"><div className="list-summary"><strong>{visitors.length}</strong><span> visitor records</span><span className="summary-separator">·</span><span>Everyone who’s stopped by, all in one place.</span></div><div className="list-intro-actions"><button className="btn-soft" onClick={() => downloadCsv(visitors)}><Download size={16} /> Export CSV</button><Link className="btn-primary-visora btn-small" to="/visitors/new"><UserRoundPlus size={16} /> Add a guest</Link></div></div>
      <section className="panel visitor-list-panel">
        <div className="visitor-toolbar"><div className="search-wrap"><Search size={17} /><input value={search} onChange={(event) => setSearch(event.target.value)} placeholder="Search a name, unit, phone…" /><kbd>⌘ K</kbd></div><div className="toolbar-divider" /><div className="filter-date"><CalendarDays size={16} /><input type="date" aria-label="From date" value={from} onChange={(event) => setFrom(event.target.value)} /><span>to</span><input type="date" aria-label="To date" value={to} onChange={(event) => setTo(event.target.value)} />{(from || to) && <button className="clear-date" onClick={() => { setFrom(''); setTo(''); }} aria-label="Clear dates"><X size={14} /></button>}</div></div>
        <div className="filter-tabs">{filters.map((item) => <button key={item} className={`filter-tab ${status === item ? 'filter-tab-active' : ''}`} onClick={() => setStatus(item)}>{filterLabel[item]}{item === 'pending' && visitors.filter((visitor) => visitor.status === 'pending').length > 0 && <span className="filter-count">{visitors.filter((visitor) => visitor.status === 'pending').length}</span>}</button>)}</div>
        {error && <div className="inline-error">{error}<button onClick={loadVisitors}>Try again</button></div>}
        <div className="recent-table-wrap"><table className="table recent-table visitor-table"><thead><tr><th>VISITOR</th><th>RESIDENT / UNIT</th><th>PURPOSE</th><th>VISIT DATE</th><th>STATUS</th><th /></tr></thead><tbody>
          {loading && <tr><td colSpan="6"><div className="table-loading"><span className="loader-ring" />Loading visitor records…</div></td></tr>}
          {!loading && visitors.map((visitor) => <tr key={visitor._id}><td><div className="visitor-person">{visitor.photo ? <img className="avatar visitor-avatar" src={visitor.photo} alt="" /> : <div className={`avatar visitor-avatar av-${(visitor.name.charCodeAt(0) % 4) + 1}`}>{visitor.name.split(/\s+/).slice(0, 2).map((part) => part[0]).join('').toUpperCase()}</div>}<div><strong>{visitor.name}</strong><small>{visitor.phone}</small></div></div></td><td><span className="unit-tag">{visitor.unit}</span><span className="resident-name">{visitor.resident?.name}</span></td><td className="purpose-cell">{visitor.purpose}{visitor.vehicle && <small className="table-subline">{visitor.vehicle}</small>}</td><td className="date-cell">{new Intl.DateTimeFormat('en', { month: 'short', day: 'numeric', year: 'numeric' }).format(new Date(visitor.scheduledAt))}<small>{new Intl.DateTimeFormat('en', { hour: 'numeric', minute: '2-digit' }).format(new Date(visitor.scheduledAt))}</small></td><td><StatusBadge status={visitor.status} /></td><td><div className="row-actions">
            {canManage && visitor.status === 'approved' && <button className="row-action-link" onClick={() => updateStatus(visitor, 'check-in', 'checked-in')}>Check in</button>}
            {canManage && visitor.status === 'checked-in' && <button className="row-action-link" onClick={() => updateStatus(visitor, 'check-out', 'checked-out')}>Check out</button>}
            {(canManage || visitor.createdBy === user?._id) && <Link className="row-menu-button" to={`/visitors/${visitor._id}/edit`} aria-label={`Edit ${visitor.name}`}><Ellipsis size={18} /></Link>}
            {canManage && <button className="row-menu-button row-delete" onClick={() => remove(visitor._id)} aria-label={`Delete ${visitor.name}`}><X size={17} /></button>}
          </div></td></tr>)}
          {!loading && visitors.length === 0 && <tr><td colSpan="6"><div className="empty-table"><span className="empty-icon"><Search size={20} /></span><strong>No visitors found</strong><span>Try adjusting your filters or add a new visitor record.</span><button className="text-link" onClick={() => { setSearch(''); setStatus('all'); setFrom(''); setTo(''); }}>Clear filters</button></div></td></tr>}
        </tbody></table></div>
        <div className="table-bottom"><span>Showing <strong>{visitors.length}</strong> matching records</span><span>Records are updated in real time</span></div>
      </section>
    </div>
  );
}
