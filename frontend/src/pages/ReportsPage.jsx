import { useEffect, useState } from 'react';
import { Bar, BarChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import { Download, FileDown, Sparkles } from 'lucide-react';
import { api } from '../lib/api.js';
import StatusBadge from '../components/StatusBadge.jsx';

const periods = [{ value: 'day', label: 'Today' }, { value: 'week', label: 'This week' }, { value: 'month', label: 'This month' }];
const csvValue = (value) => `"${String(value ?? '').replace(/"/g, '""')}"`;

export default function ReportsPage() {
  const [period, setPeriod] = useState('week');
  const [data, setData] = useState(null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const [reloadKey, setReloadKey] = useState(0);
  useEffect(() => {
    setLoading(true);
    setError('');
    api(`/dashboard/reports?period=${period}`).then(setData).catch((requestError) => setError(requestError.message)).finally(() => setLoading(false));
  }, [period, reloadKey]);
  const exportCsv = () => {
    if (!data) return;
    const records = [['Visitor', 'Phone', 'Resident', 'Unit', 'Purpose', 'Vehicle', 'Status', 'Visit date'], ...data.visitors.map((visitor) => [visitor.name, visitor.phone, visitor.resident?.name, visitor.unit, visitor.purpose, visitor.vehicle, visitor.status, new Date(visitor.scheduledAt).toLocaleString()])];
    const url = URL.createObjectURL(new Blob([records.map((row) => row.map(csvValue).join(',')).join('\r\n')], { type: 'text/csv;charset=utf-8;' }));
    const link = document.createElement('a');
    link.href = url;
    link.download = `visora-${period}-report-${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    URL.revokeObjectURL(url);
  };
  const statuses = ['checked-in', 'approved', 'pending', 'checked-out', 'rejected'];
  return (
    <div className="reports-page">
      <div className="report-controls"><div className="period-toggle">{periods.map((item) => <button key={item.value} className={period === item.value ? 'period-active' : ''} onClick={() => setPeriod(item.value)}>{item.label}</button>)}</div><button className="btn-soft" onClick={exportCsv} disabled={!data || !data.visitors.length}><Download size={16} /> Download CSV</button></div>
      {error && <div className="inline-error">{error}<button onClick={() => setReloadKey((key) => key + 1)}>Retry</button></div>}
      {loading || !data ? <div className="page-loading"><div className="loader-ring" />Putting your report together…</div> : <>
        <div className="report-metrics">{[['Total visitors', Object.values(data.summary).reduce((sum, value) => sum + value, 0), 'People welcomed in this period'], ['Checked in', data.summary['checked-in'], 'Guests currently on site'], ['Pending approval', data.summary.pending, 'Requests to review']].map(([label, count, hint], index) => <article className="panel report-metric" key={label}><div className={`metric-decoration metric-decoration-${index}`} /><span className="panel-eyebrow">{label.toUpperCase()}</span><strong>{count}</strong><small>{hint}</small></article>)}</div>
        <div className="reports-grid">
          <section className="panel report-chart-panel"><div className="panel-heading"><div><div className="panel-eyebrow">VISITOR BREAKDOWN</div><h2>Every arrival, accounted for.</h2><p>Visitor status across {period === 'day' ? 'today' : period === 'week' ? 'this week' : 'this month'}</p></div><span className="report-chart-icon"><Sparkles size={18} /></span></div><div className="report-chart-wrap"><ResponsiveContainer width="100%" height="100%"><BarChart data={statuses.map((status) => ({ status: status === 'checked-in' ? 'On site' : status === 'checked-out' ? 'Departed' : status === 'approved' ? 'Expected' : status === 'pending' ? 'Pending' : 'Declined', count: data.summary[status] }))} margin={{ top: 16, right: 12, left: -20, bottom: 0 }}><CartesianGrid vertical={false} stroke="#eef0f6" strokeDasharray="3 5" /><XAxis dataKey="status" axisLine={false} tickLine={false} tick={{ fill: '#9295a6', fontSize: 11, fontFamily: 'DM Sans' }} dy={10} /><YAxis allowDecimals={false} axisLine={false} tickLine={false} tick={{ fill: '#a2a4b2', fontSize: 11 }} /><Tooltip cursor={{ fill: '#f6f5ff' }} contentStyle={{ border: '1px solid #eeeff5', borderRadius: 10, fontSize: 12 }} formatter={(value) => [value, 'Visitors']} /><Bar dataKey="count" fill="#6a5de8" radius={[6, 6, 0, 0]} maxBarSize={38} /></BarChart></ResponsiveContainer></div></section>
          <section className="panel status-breakdown"><div className="panel-eyebrow">STATUS SUMMARY</div><h2>How things are going.</h2><p className="status-breakdown-sub">A little snapshot of your community.</p><div className="breakdown-rows">{statuses.map((status) => <div key={status} className="breakdown-row"><span className={`breakdown-dot breakdown-${status}`} /><span>{status === 'checked-in' ? 'On the property' : status === 'checked-out' ? 'Checked out' : status === 'approved' ? 'Expected today' : status === 'pending' ? 'Awaiting approval' : 'Declined'}</span><strong>{data.summary[status]}</strong></div>)}</div><div className="report-calm-note"><Sparkles size={15} /> Everything is looking good.</div></section>
        </div>
        <section className="panel report-records"><div className="recent-header"><div><div className="panel-eyebrow">VISITOR DETAILS</div><h2>Recent in this period</h2></div><button className="text-link" onClick={exportCsv}><FileDown size={15} /> Export all <Download size={14} /></button></div><div className="recent-table-wrap"><table className="table recent-table"><thead><tr><th>VISITOR</th><th>RESIDENT</th><th>REASON</th><th>DATE</th><th>STATUS</th></tr></thead><tbody>{data.visitors.slice(0, 10).map((visitor) => <tr key={visitor._id}><td><div className="visitor-person"><div className="avatar visitor-avatar av-2">{visitor.name.split(/\s+/).slice(0, 2).map((part) => part[0]).join('').toUpperCase()}</div><div><strong>{visitor.name}</strong><small>{visitor.phone}</small></div></div></td><td><span className="resident-name">{visitor.resident?.name}</span><span className="unit-tag">{visitor.unit}</span></td><td className="purpose-cell">{visitor.purpose}</td><td className="date-cell">{new Intl.DateTimeFormat('en', { month: 'short', day: 'numeric' }).format(new Date(visitor.scheduledAt))}</td><td><StatusBadge status={visitor.status} /></td></tr>)}{data.visitors.length === 0 && <tr><td colSpan="5"><div className="empty-table">No visitor records for this period yet.</div></td></tr>}</tbody></table></div></section>
      </>}
    </div>
  );
}
