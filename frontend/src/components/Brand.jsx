import { ShieldCheck } from 'lucide-react';

export default function Brand({ compact = false }) {
  return (
    <div className={`brand-mark ${compact ? 'brand-compact' : ''}`}>
      <span className="brand-icon"><ShieldCheck size={19} strokeWidth={2.2} /></span>
      {!compact && <span className="brand-name">visora<span>.</span></span>}
    </div>
  );
}
