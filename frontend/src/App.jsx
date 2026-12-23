import { lazy, Suspense } from 'react';
import { Navigate, Route, Routes } from 'react-router-dom';
import { BrowserRouter } from 'react-router-dom';
import { useAuth } from './state/AuthContext.jsx';
import Layout from './components/Layout.jsx';

const LoginPage = lazy(() => import('./pages/LoginPage.jsx'));
const DashboardPage = lazy(() => import('./pages/DashboardPage.jsx'));
const VisitorsPage = lazy(() => import('./pages/VisitorsPage.jsx'));
const VisitorFormPage = lazy(() => import('./pages/VisitorFormPage.jsx'));
const ApprovalsPage = lazy(() => import('./pages/ApprovalsPage.jsx'));
const InboxPage = lazy(() => import('./pages/InboxPage.jsx'));
const ReportsPage = lazy(() => import('./pages/ReportsPage.jsx'));
const TeamPage = lazy(() => import('./pages/TeamPage.jsx'));

function RoutedApp() {
  const { user, loading } = useAuth();
  if (loading) return <div className="app-loading"><div className="loader-ring" /><span>Getting Visora ready…</span></div>;
  return (
    <Suspense fallback={<div className="app-loading"><div className="loader-ring" /><span>Getting Visora ready…</span></div>}>
    <Routes>
      <Route path="/login" element={user ? <Navigate to="/" replace /> : <LoginPage />} />
      <Route path="/register" element={user ? <Navigate to="/" replace /> : <LoginPage register />} />
      <Route element={user ? <Layout /> : <Navigate to="/login" replace />}>
        <Route index element={<DashboardPage />} />
        <Route path="visitors" element={<VisitorsPage />} />
        <Route path="visitors/new" element={<VisitorFormPage />} />
        <Route path="visitors/:id/edit" element={<VisitorFormPage />} />
        <Route path="approvals" element={<RoleRoute role="resident"><ApprovalsPage /></RoleRoute>} />
        <Route path="inbox" element={<InboxPage />} />
        <Route path="reports" element={<RoleRoute roles={['admin', 'security']}><ReportsPage /></RoleRoute>} />
        <Route path="team" element={<RoleRoute role="admin"><TeamPage /></RoleRoute>} />
      </Route>
      <Route path="*" element={<Navigate to={user ? '/' : '/login'} replace />} />
    </Routes>
    </Suspense>
  );
}

function RoleRoute({ role, roles, children }) {
  const { user } = useAuth();
  const allowed = role ? user?.role === role : roles.includes(user?.role);
  return allowed ? children : <Navigate to="/" replace />;
}

export default function App() {
  return <BrowserRouter><RoutedApp /></BrowserRouter>;
}
