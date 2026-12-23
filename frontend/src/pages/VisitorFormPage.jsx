import { useEffect, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { ArrowLeft, Camera, Check, ChevronDown, ImagePlus, Info, UserRoundPlus } from 'lucide-react';
import { api } from '../lib/api.js';
import { useAuth } from '../state/AuthContext.jsx';

const localDateTime = () => {
  const date = new Date();
  date.setMinutes(date.getMinutes() - date.getTimezoneOffset());
  return date.toISOString().slice(0, 16);
};

export default function VisitorFormPage() {
  const { id } = useParams();
  const { user } = useAuth();
  const navigate = useNavigate();
  const isResident = user?.role === 'resident';
  const [residents, setResidents] = useState([]);
  const [form, setForm] = useState({ name: '', phone: '', purpose: '', unit: user?.unit || '', vehicle: '', scheduledAt: localDateTime(), resident: '', photo: '' });
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [loaded, setLoaded] = useState(!id);

  useEffect(() => {
    if (['admin', 'security'].includes(user?.role)) api('/users').then(({ users }) => setResidents(users.filter((person) => person.role === 'resident'))).catch((requestError) => setError(requestError.message));
    if (id) api(`/visitors/${id}`).then(({ visitor }) => {
      setForm({ name: visitor.name, phone: visitor.phone, purpose: visitor.purpose, unit: visitor.unit, vehicle: visitor.vehicle || '', scheduledAt: new Date(new Date(visitor.scheduledAt).getTime() - new Date(visitor.scheduledAt).getTimezoneOffset() * 60000).toISOString().slice(0, 16), resident: visitor.resident?._id || '', photo: visitor.photo || '' });
    }).catch((requestError) => setError(requestError.message)).finally(() => setLoaded(true));
  }, [id, user?.role]);

  const update = (event) => setForm((current) => ({ ...current, [event.target.name]: event.target.value }));
  const choosePhoto = (event) => {
    const file = event.target.files?.[0];
    if (!file) return;
    if (!file.type.startsWith('image/')) return setError('Choose an image file for the visitor photo.');
    if (file.size > 3 * 1024 * 1024) return setError('Photo must be smaller than 3 MB.');
    const reader = new FileReader();
    reader.onload = () => { setForm((current) => ({ ...current, photo: reader.result })); setError(''); };
    reader.onerror = () => setError('We couldn’t read that photo. Please try another file.');
    reader.readAsDataURL(file);
  };
  const submit = async (event) => {
    event.preventDefault();
    setError('');
    if (!/^[+\d\s().-]{7,20}$/.test(form.phone.trim())) return setError('Enter a valid phone number.');
    setBusy(true);
    try {
      const payload = { ...form };
      if (isResident && !id) payload.resident = user?._id;
      if (isResident && id) delete payload.resident;
      await api(id ? `/visitors/${id}` : '/visitors', { method: id ? 'PATCH' : 'POST', body: JSON.stringify(payload) });
      navigate('/visitors', { state: { created: !id } });
    } catch (requestError) { setError(requestError.message); }
    finally { setBusy(false); }
  };

  if (!loaded) return <div className="page-loading"><div className="loader-ring" />Loading visitor details…</div>;
  return (
    <div className="visitor-form-page">
      <Link to="/visitors" className="back-link"><ArrowLeft size={16} /> Back to visitor log</Link>
      <div className="form-page-grid">
        <form className="panel guest-form" onSubmit={submit}>
          <div className="form-panel-title"><span className="form-title-icon"><UserRoundPlus size={20} /></span><div><h2>{id ? 'Update visitor details' : 'A new hello.'}</h2><p>{id ? 'Make changes to this visitor’s record.' : 'Add someone to the guest list and give them a warm welcome.'}</p></div></div>
          {error && <div className="form-alert">{error}</div>}
          <div className="form-section-label"><span>01</span> WHO’S VISITING?</div>
          <div className="form-grid">
            <label className="field-label">Visitor’s full name <span className="required">*</span><input className="form-control visora-input" name="name" value={form.name} onChange={update} placeholder="e.g. Alex Morgan" required maxLength={80} /></label>
            <label className="field-label">Phone number <span className="required">*</span><input className="form-control visora-input" name="phone" value={form.phone} onChange={update} placeholder="+1 (555) 000-0000" required maxLength={20} /></label>
            <label className="field-label">Reason for visit <span className="required">*</span><span className="select-wrap"><select className="form-select visora-input" name="purpose" value={form.purpose} onChange={update} required><option value="" disabled>Choose a reason</option>{['Family or friend', 'Food delivery', 'Package delivery', 'Home maintenance', 'Healthcare visit', 'Professional service', 'Other'].map((purpose) => <option key={purpose}>{purpose}</option>)}</select><ChevronDown size={16} /></span></label>
            <label className="field-label">Vehicle number <span className="optional">(optional)</span><input className="form-control visora-input" name="vehicle" value={form.vehicle} onChange={update} placeholder="e.g. ABC 1234" maxLength={20} /></label>
          </div>
          <div className="form-section-label section-gap"><span>02</span> WHERE & WHEN?</div>
          <div className="form-grid">
            {isResident ? <label className="field-label">Your home / unit<input className="form-control visora-input" value={user?.unit || ''} disabled /><small className="input-hint">This is the unit associated with your account.</small></label> : <label className="field-label">Resident to visit <span className="required">*</span><span className="select-wrap"><select className="form-select visora-input" name="resident" value={form.resident} onChange={(event) => { const resident = residents.find((person) => person._id === event.target.value); setForm((old) => ({ ...old, resident: event.target.value, unit: resident?.unit || '' })); }} required><option value="" disabled>Select a resident</option>{residents.map((resident) => <option key={resident._id} value={resident._id}>{resident.name} {resident.unit ? `· ${resident.unit}` : ''}</option>)}</select><ChevronDown size={16} /></span></label>}
            <label className="field-label">{isResident ? 'Visit date & time' : 'Home / unit number'} <span className="required">*</span>{isResident ? <input className="form-control visora-input" name="scheduledAt" type="datetime-local" value={form.scheduledAt} onChange={update} required /> : <input className="form-control visora-input" name="unit" value={form.unit} onChange={update} placeholder="e.g. A-204" required maxLength={30} disabled={Boolean(residents.find((person) => person._id === form.resident)?.unit)} />}</label>
            {!isResident && <label className="field-label">Expected date & time <span className="required">*</span><input className="form-control visora-input" name="scheduledAt" type="datetime-local" value={form.scheduledAt} onChange={update} required /></label>}
          </div>
          <div className="form-section-label section-gap"><span>03</span> A FACE TO THE NAME <span className="optional">(optional)</span></div>
          <label className={`photo-drop ${form.photo ? 'photo-drop-filled' : ''}`}>
            {form.photo ? <><img src={form.photo} alt="Visitor preview" /><span className="photo-change"><Camera size={15} /> Change photo</span></> : <><span className="photo-drop-icon"><ImagePlus size={20} /></span><span><strong>Add a visitor photo</strong><small>JPG, PNG or WebP · Max 3 MB</small></span><span className="photo-browse">Browse files</span></>}
            <input type="file" accept="image/*" onChange={choosePhoto} hidden />
          </label>
          <div className="form-submit-row"><span><Info size={15} /> {isResident ? 'Security can check in your guest when they arrive.' : 'Visitor information is only shared with your community.'}</span><button className="btn-primary-visora" type="submit" disabled={busy}>{busy ? 'Saving…' : id ? 'Save changes' : 'Add to visitor log'} {!busy && <Check size={16} />}</button></div>
        </form>
        <aside className="form-side-note"><div className="side-note-art"><div className="art-sun" /><div className="art-house"><span /><i /><b /></div><div className="art-path" /></div><span className="note-kicker">A LITTLE PEACE OF MIND</span><h3>Good visits start with a warm welcome.</h3><p>Keeping a simple record helps security greet every guest with confidence and keeps your neighbours in the loop.</p><div className="note-check"><span><Check size={13} /></span><div><strong>Thoughtfully protected</strong><small>Your visitor information stays within the community.</small></div></div><div className="note-check"><span><Check size={13} /></span><div><strong>Easy to keep up</strong><small>Update visit status as plans change.</small></div></div></aside>
      </div>
    </div>
  );
}
