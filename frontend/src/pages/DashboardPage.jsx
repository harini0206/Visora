import { useEffect, useState } from 'react';
import { Area, AreaChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import { ArrowDownRight, ArrowRight, ArrowUpRight, Clock3, DoorOpen, Plus, UsersRound, UserRoundCheck } from 'lucide-react';
import { Link } from 'react-router-dom';
import { api } from '../lib/api.js';
import { useAuth } from '../state/AuthContext.jsx';
import StatusBadge from '../components/StatusBadge.jsx';

const statInfo = [
  { key: 'total', label: 'Total visitors', icon: UsersRound, iconClass: 'stat-icon-blue', trend: '12.8%', up: true, footnote: 'vs. last month' },
  { key: 'today', label: "Today's visits", icon: Clock3, iconClass: 'stat-icon-purple', trend: '8.2%', up: true, footnote: 'vs. yesterday' },
  { key: 'checkedIn', label: 'On the property', icon: DoorOpen, iconClass: 'stat-icon-green', trend: 'Live', up: null, footnote: 'right now' },
  { key: 'pending', label: 'Awaiting approval', icon: UserRoundCheck, iconClass: 'stat-icon-orange', trend: 'Needs review', up: null, footnote: 'resident requests' },
];

function initials(name = '') { return name.split(/\s+/).slice(0, 2).map((part) => part[0]).join('').toUpperCase(); }
function timeAgo(value) {
  const minutes = Math.max(0, Math.round((Date.now() - new Date(value).getTime()) / 60000));
  if (minutes < 1) return 'Just now';
  if (minutes < 60) return `${minutes} min ago`;
  if (minutes < 1440) return `${Math.floor(minutes / 60)} hr ago`;
  return new Intl.DateTimeFormat('en', { month: 'short', day: 'numeric' }).format(new Date(value));
}

export default function DashboardPage() {
  const [data, setData] = useState(null);
  const [error, setError] = useState('');
  const { user } = useAuth();
  const isResident = user?.role === 'resident';
  useEffect(() => { api('/dashboard').then(setData).catch((requestError) => setError(requestError.message)); }, []);

  if (error) return <div className="notice-error">{error}<button onClick={() => window.location.reload()}>Retry</button></div>;
  if (!data) return <div className="page-loading"><div className="loader-ring" />Loading your community overview…</div>;
  const chartData = data.daily.map((point) => ({ ...point, visitors: point.visitors || 0 }));
  return (
    <div className="dashboard-page">
      <div className="welcome-strip">
        <div className="welcome-copy"><span className="welcome-emoji">✦</span><div><strong>A lovely day to feel at home, {user?.name?.split(' ')[0]}.</strong><p>Here’s the latest from your community at a glance.</p></div></div>
        {isResident ? <Link className="welcome-link" to="/approvals">Review arrivals <ArrowRight size={15} /></Link> : <Link className="welcome-link" to="/visitors/new">Add a visitor <ArrowRight size={15} /></Link>}
      </div>
      <section className="stats-grid">
        {statInfo.map(({ key, label, icon: Icon, iconClass, trend, up, footnote }, index) => (
          <article className={`stat-card stat-card-${index}`} key={key}>
            <div className="stat-top"><span className={`stat-icon ${iconClass}`}><Icon size={19} /></span><span className="stat-more" aria-hidden="true">· · ·</span></div>
            <div className="stat-label">{label}</div><div className="stat-number">{data.stats[key].toLocaleString()}</div>
            <div className="stat-foot"><span className={up === null ? 'stat-tag stat-tag-neutral' : up ? 'stat-tag stat-tag-up' : 'stat-tag stat-tag-down'}>{up === true ? <ArrowUpRight size={13} /> : up === false ? <ArrowDownRight size={13} /> : <span className="live-pulse" />}{trend}</span><span>{footnote}</span></div>
          </article>
        ))}
      </section>
      <div className="dashboard-main-grid">
        <section className="panel activity-chart-panel">
          <div className="panel-heading"><div><div className="panel-eyebrow">VISITOR ACTIVITY</div><h2>A little more connected.</h2><p>Visitors welcomed over the last 7 days</p></div><div className="chart-period"><span className="period-dot" /> Last 7 days</div></div>
          <div className="chart-total"><strong>{data.stats.total}</strong><span>visitors in all</span></div>
          <div className="chart-wrap"><ResponsiveContainer width="100%" height="100%"><AreaChart data={chartData} margin={{ top: 10, right: 6, left: -20, bottom: 0 }}><defs><linearGradient id="visitorGradient" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stopColor="#6559e8" stopOpacity={0.19} /><stop offset="96%" stopColor="#6559e8" stopOpacity={0} /></linearGradient></defs><CartesianGrid vertical={false} stroke="#eef0f6" strokeDasharray="3 5" /><XAxis dataKey="day" axisLine={false} tickLine={false} tick={{ fill: '#9a9daf', fontSize: 11, fontFamily: 'DM Sans' }} dy={11} /><YAxis allowDecimals={false} axisLine={false} tickLine={false} tick={{ fill: '#a2a4b2', fontSize: 11, fontFamily: 'DM Sans' }} /><Tooltip contentStyle={{ border: '1px solid #eeeff5', borderRadius: 10, boxShadow: '0 8px 24px #20204414', fontSize: 12 }} formatter={(value) => [`${value} visitors`, 'Visits']} /><Area type="monotone" dataKey="visitors" stroke="#6559e8" strokeWidth={2.5} fill="url(#visitorGradient)" activeDot={{ r: 5, fill: '#6559e8', stroke: '#fff', strokeWidth: 3 }} /></AreaChart></ResponsiveContainer></div>
          <div className="chart-bottom"><span>Activity is looking steady this week <span className="sparkle-pink">✦</span></span><span>Last updated just now</span></div>
        </section>
        <section className="panel quick-actions-panel">
          <div className="panel-heading compact-heading"><div><div className="panel-eyebrow">QUICK ACTIONS</div><h2>Make it happen.</h2></div></div>
          <div className="quick-action-list">
            <Link to="/visitors/new" className="quick-action"><span className="quick-action-icon qa-purple"><Plus size={18} /></span><span><strong>Register a visitor</strong><small>Let someone in</small></span><ArrowRight size={16} /></Link>
            {!isResident && <Link to="/visitors" className="quick-action"><span className="quick-action-icon qa-blue"><UserRoundCheck size={18} /></span><span><strong>Review arrivals</strong><small>{data.stats.pending} requests in the log</small></span><ArrowRight size={16} /></Link>}
            <Link to="/visitors" className="quick-action"><span className="quick-action-icon qa-green"><UsersRound size={18} /></span><span><strong>Explore visitor log</strong><small>Search the community log</small></span><ArrowRight size={16} /></Link>
            <Link to="/inbox" className="quick-action"><span className="quick-action-icon qa-orange"><Clock3 size={18} /></span><span><strong>Message your team</strong><small>Keep everyone in the loop</small></span><ArrowRight size={16} /></Link>
          </div>
          <div className="quick-tip"><span>✦</span><p><strong>A little peace of mind.</strong><br />Every arrival is accounted for, so everyone feels right at home.</p></div>
        </section>
      </div>
      <section className="panel recent-panel">
        <div className="recent-header"><div><div className="panel-eyebrow">THE LATEST</div><h2>Recent arrivals & hellos</h2></div><Link to="/visitors" className="text-link">View visitor log <ArrowRight size={15} /></Link></div>
        <div className="recent-table-wrap"><table className="table recent-table"><thead><tr><th>VISITOR</th><th>VISITING</th><th>REASON</th><th>STATUS</th><th>TIME</th><th /></tr></thead><tbody>
          {data.recent.map((visitor) => <tr key={visitor._id}><td><div className="visitor-person"><div className={`avatar visitor-avatar av-${(visitor.name.charCodeAt(0) % 4) + 1}`}>{initials(visitor.name)}</div><div><strong>{visitor.name}</strong><small>{visitor.phone}</small></div></div></td><td><span className="unit-tag">{visitor.unit}</span><span className="resident-name">{visitor.resident?.name}</span></td><td className="purpose-cell">{visitor.purpose}</td><td><StatusBadge status={visitor.status} /></td><td className="time-cell">{timeAgo(visitor.createdAt)}</td><td><button className="row-arrow" onClick={() => window.location.assign('/visitors')} aria-label="View visitor"><ArrowRight size={16} /></button></td></tr>)}
          {!data.recent.length && <tr><td colSpan="6"><div className="empty-table">No visitor records yet. Start by welcoming someone in.</div></td></tr>}
        </tbody></table></div>
        <Link to="/visitors" className="recent-mobile-link">See all visitor records <ArrowRight size={15} /></Link>
      </section>
    </div>
  );
}

