export default function StatusBadge({ status }) {
  const labels = {
    pending: 'Awaiting approval', approved: 'Expected', rejected: 'Declined',
    'checked-in': 'Checked in', 'checked-out': 'Checked out',
  };
  return <span className={`status-pill status-${status}`}>{labels[status] || status}</span>;
}
