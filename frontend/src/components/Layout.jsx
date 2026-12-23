import { useState } from 'react';
import { NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom';
import {
  LayoutDashboard, UsersRound, UserRoundCheck, MessageCircle, ChartNoAxesCombined,
  ContactRound, Plus, Bell, Menu, X, LogOut, ShieldCheck, Clock3, ArrowRight,
} from 'lucide-react';
import { useAuth } from '../state/AuthContext.jsx';
import { api } from '../lib/api.js';
import Brand from './Brand.jsx';

const links = [
  { to: '/', label: 'Overview', icon: LayoutDashboard },
  { to: '/visitors', label: 'Visitors', icon: UsersRound },
  { to: '/approvals', label: 'Approvals', icon: UserRoundCheck, residentOnly: true },
  { to: '/inbox', label: 'Inbox', icon: MessageCircle },
  { to: '/reports', label: 'Reports', icon: ChartNoAxesCombined, staffOnly: true },
  { to: '/team', label: 'People', icon: ContactRound, adminOnly: true },
];

const pageMeta = {
  '/': ['Good morning', 'Here’s what’s happening in your community today.'],
  '/visitors': ['Visitor log', 'Keep track of every guest, delivery and service visit.'],
  '/approvals': ['Visit approvals', 'Review and respond to incoming visitor requests.'],
  '/inbox': ['Your inbox', 'Stay connected with residents and security.'],
  '/reports': ['Reports & insights', 'Understand visitor activity across your community.'],
  '/team': ['People & access', 'Manage the people who make your community feel like home.'],
};

function initials(name = '') {
  return name.split(/\s+/).slice(0, 2).map((part) => part[0]).join('').toUpperCase();
}

export default function Layout() {
  const { user, signOut } = useAuth();
  const [mobileOpen, setMobileOpen] = useState(false);
  const [notificationsOpen, setNotificationsOpen] = useState(false);
  const [notifications, setNotifications] = useState([]);
  const [notificationError, setNotificationError] = useState('');
  const [notificationBusy, setNotificationBusy] = useState(false);
  const location = useLocation();
  const navigate = useNavigate();
  const meta = pageMeta[location.pathname] || ['Visora', 'A safer, smoother welcome starts here.'];
  const visibleLinks = links.filter((link) =>
    (!link.residentOnly || user?.role === 'resident') &&
    (!link.staffOnly || ['admin', 'security'].includes(user?.role)) &&
    (!link.adminOnly || user?.role === 'admin'));

  const signOutAndLeave = () => { signOut(); navigate('/login'); };
  const toggleNotifications = async () => {
    if (notificationsOpen) {
      setNotificationsOpen(false);
      return;
    }
    setNotificationsOpen(true);
    setNotificationError('');
    setNotificationBusy(true);
    try {
      const { visitors } = await api('/visitors');
      setNotifications(visitors.filter((visitor) => ['pending', 'checked-in'].includes(visitor.status)).slice(0, 5));
    } catch (requestError) {
      setNotificationError(requestError.message);
    } finally {
      setNotificationBusy(false);
    }
  };
  const openNotification = () => {
    setNotificationsOpen(false);
    navigate(user?.role === 'resident' ? '/approvals' : '/visitors');
  };
  return (
    <div className="app-shell">
      {mobileOpen && <button className="mobile-backdrop" onClick={() => setMobileOpen(false)} aria-label="Close navigation" />}
      <aside className={`sidebar ${mobileOpen ? 'sidebar-open' : ''}`}>
        <div className="sidebar-brand"><Brand /><button className="icon-button mobile-close" onClick={() => setMobileOpen(false)} aria-label="Close menu"><X size={20} /></button></div>
        <div className="community-switcher">
          <div className="community-logo">S</div>
          <div><strong>Solstice Gardens</strong><small>Residential community</small></div>
        </div>
        <div className="nav-caption">WORKSPACE</div>
        <nav className="side-nav">
          {visibleLinks.map(({ to, label, icon: Icon }) => (
            <NavLink key={to} to={to} end={to === '/'} onClick={() => setMobileOpen(false)} className={({ isActive }) => `nav-item ${isActive ? 'nav-active' : ''}`}>
              <Icon size={18} strokeWidth={1.9} /><span>{label}</span>
              {to === '/approvals' && user?.role === 'resident' && <span className="nav-dot" />}
            </NavLink>
          ))}
        </nav>
        <div className="sidebar-spacer" />
        <div className="sidebar-help"><div className="help-shield"><ShieldCheck size={19} /></div><strong>Your community,<br />a little more secure.</strong><span>Visitor access is monitored by Visora.</span></div>
        <div className="sidebar-profile">
          <div className="avatar avatar-user">{initials(user?.name)}</div>
          <div className="profile-copy"><strong>{user?.name}</strong><small>{user?.role || 'member'}</small></div>
          <button className="icon-button profile-menu" onClick={signOutAndLeave} aria-label="Sign out"><LogOut size={17} /></button>
        </div>
      </aside>
      <main className="main-panel">
        <header className="topbar">
          <button className="icon-button mobile-menu" onClick={() => setMobileOpen(true)} aria-label="Open menu"><Menu size={21} /></button>
          <div className="breadcrumb"><span>Solstice Gardens</span><span className="crumb-slash">/</span><strong>{location.pathname === '/' ? 'Overview' : meta[0]}</strong></div>
          <div className="topbar-right">
            <span className="today-date">{new Intl.DateTimeFormat('en', { weekday: 'short', month: 'short', day: 'numeric' }).format(new Date())}</span>
            <div className="notification-wrap"><button className="icon-button notification-button" aria-label="Notifications" aria-expanded={notificationsOpen} onClick={toggleNotifications}><Bell size={19} />{notifications.length > 0 && <i />}</button>
              {notificationsOpen && <div className="notification-popover"><div className="notification-heading"><div><strong>Community updates</strong><small>Visitor arrivals & requests</small></div><button className="notification-view-all" onClick={openNotification}>View all <ArrowRight size={13} /></button></div>
                {notificationError && <p className="notification-message notification-error">{notificationError}</p>}
                {notificationBusy ? <p className="notification-message">Checking for updates…</p> : !notificationError && notifications.length === 0 ? <p className="notification-message">You’re all caught up. No new arrivals.</p> : notifications.map((visitor) => <button key={visitor._id} className="notification-item" onClick={openNotification}><span className={`notification-item-icon ${visitor.status === 'checked-in' ? 'notification-arrival' : ''}`}><Clock3 size={15} /></span><span><strong>{visitor.name} {visitor.status === 'checked-in' ? 'has arrived' : 'is awaiting approval'}</strong><small>{visitor.purpose} · {visitor.unit}</small></span><ArrowRight size={14} /></button>)}
              </div>}
            </div>
            <div className="topbar-divider" />
            <div className="avatar avatar-top">{initials(user?.name)}</div>
          </div>
        </header>
        <div className="page-content">
          <div className="page-heading">
            <div><div className="eyebrow">{location.pathname === '/' ? 'COMMUNITY OVERVIEW' : 'SOLSTICE GARDENS'}</div><h1>{meta[0]}{location.pathname === '/' ? <span className="heading-period">.</span> : null}</h1><p>{meta[1]}</p></div>
            {location.pathname !== '/inbox' && location.pathname !== '/team' && (
              <button className="btn-primary-visora" onClick={() => navigate('/visitors/new')}><Plus size={18} /> {user?.role === 'resident' ? 'Add a guest' : 'Register visitor'}</button>
            )}
          </div>
          <Outlet />
        </div>
        <footer className="app-footer"><span><span className="footer-dot" /> All systems operational</span><span>Visora <b>·</b> Community access, thoughtfully managed.</span></footer>
      </main>
    </div>
  );
}
