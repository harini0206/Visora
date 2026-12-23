import { useEffect, useMemo, useRef, useState } from 'react';
import { ArrowUp, ChevronDown, MessageCircle, Search, ShieldCheck } from 'lucide-react';
import { api } from '../lib/api.js';
import { useAuth } from '../state/AuthContext.jsx';

function initials(name = '') { return name.split(/\s+/).slice(0, 2).map((part) => part[0]).join('').toUpperCase(); }

export default function InboxPage() {
  const { user } = useAuth();
  const [contacts, setContacts] = useState([]);
  const [messages, setMessages] = useState([]);
  const [selectedId, setSelectedId] = useState('');
  const [body, setBody] = useState('');
  const [search, setSearch] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const endRef = useRef(null);

  const load = () => api('/messages').then(({ contacts: people, messages: items }) => {
    setContacts(people);
    setMessages(items);
    setSelectedId((current) => current || people[0]?._id || '');
  }).catch((requestError) => setError(requestError.message));
  useEffect(() => { load(); }, []);
  useEffect(() => { endRef.current?.scrollIntoView({ behavior: 'smooth' }); }, [messages, selectedId]);
  const selected = contacts.find((person) => person._id === selectedId);
  const conversation = useMemo(() => messages.filter((message) =>
    (message.sender?._id === user?._id && message.recipient?._id === selectedId) ||
    (message.sender?._id === selectedId && message.recipient?._id === user?._id)), [messages, selectedId, user?._id]);
  const filteredContacts = contacts.filter((contact) => contact.name.toLowerCase().includes(search.toLowerCase()));

  const send = async (event) => {
    event.preventDefault();
    if (!selectedId || !body.trim()) return;
    setError('');
    setBusy(true);
    try {
      const { message } = await api('/messages', { method: 'POST', body: JSON.stringify({ recipient: selectedId, body: body.trim() }) });
      setMessages((items) => [...items, message]);
      setBody('');
    } catch (requestError) { setError(requestError.message); }
    finally { setBusy(false); }
  };

  return (
    <div className="inbox-layout panel">
      <aside className="inbox-contacts">
        <div className="inbox-sidebar-title"><div><h2>Messages</h2><p>Your people, all in one place.</p></div></div>
        <div className="inbox-search"><Search size={16} /><input placeholder="Find someone…" value={search} onChange={(event) => setSearch(event.target.value)} /></div>
        <div className="inbox-section-label">YOUR COMMUNITY <span>{filteredContacts.length}</span></div>
        <div className="contact-list">
          {filteredContacts.map((contact, index) => <button key={contact._id} onClick={() => setSelectedId(contact._id)} className={`contact-item ${selectedId === contact._id ? 'contact-selected' : ''}`}>
            <div className={`avatar contact-avatar av-${(index % 4) + 1}`}>{initials(contact.name)}{contact.role === 'security' && <span className="contact-online" />}</div><span className="contact-copy"><strong>{contact.name}</strong><small>{contact.role === 'security' ? 'Community security' : `Resident${contact.unit ? ` · ${contact.unit}` : ''}`}</small></span><span className="contact-state">{contact.role === 'security' && <i />}</span>
          </button>)}
          {filteredContacts.length === 0 && <div className="contact-empty">No community members match.</div>}
        </div>
        <div className="inbox-sidebar-note"><ShieldCheck size={17} /><span>Messages are shared only with your community.</span></div>
      </aside>
      <section className="conversation">
        {selected ? <>
          <div className="conversation-header"><div className={`avatar conversation-avatar av-${(selected.name.charCodeAt(0) % 4) + 1}`}>{initials(selected.name)}</div><div className="conversation-person"><strong>{selected.name}</strong><small>{selected.role === 'security' ? 'Community security' : `Resident${selected.unit ? ` · ${selected.unit}` : ''}`}</small></div><span className="conversation-status"><i /> Within your community</span></div>
          <div className="message-stream">
            <div className="day-divider"><span />TODAY<span /></div>
            {conversation.length === 0 && <div className="conversation-welcome"><div className="welcome-message-icon"><MessageCircle size={21} /></div><strong>Start a friendly conversation.</strong><p>Share a quick update with {selected.name.split(' ')[0]}.</p><div className="suggested-messages">{['Hi! Just checking in.', 'Thanks for letting me know!'].map((suggestion) => <button key={suggestion} onClick={() => setBody(suggestion)}>{suggestion}</button>)}</div></div>}
            {conversation.map((message, index) => {
              const own = message.sender?._id === user?._id;
              return <div key={message._id || `${index}`} className={`message-row ${own ? 'message-own' : ''}`}>{!own && <div className={`avatar message-avatar av-${(message.sender?.name.charCodeAt(0) % 4) + 1}`}>{initials(message.sender?.name)}</div>}<div className="message-content"><div className="message-bubble">{message.body}</div><span className="message-time">{new Intl.DateTimeFormat('en', { hour: 'numeric', minute: '2-digit' }).format(new Date(message.createdAt))}{own && ' · Sent'}</span></div></div>;
            })}
            <div ref={endRef} />
          </div>
          {error && <div className="inbox-error">{error}</div>}
          <form className="message-compose" onSubmit={send}><textarea value={body} onChange={(event) => setBody(event.target.value)} maxLength={1000} placeholder={`Write a message to ${selected.name.split(' ')[0]}…`} rows="1" onKeyDown={(event) => { if (event.key === 'Enter' && !event.shiftKey) { event.preventDefault(); event.currentTarget.form.requestSubmit(); } }} /><div className="compose-toolbar"><span>Messages stay in your community <ChevronDown size={13} /></span><button type="submit" className="send-button" disabled={busy || !body.trim()} aria-label="Send message">{busy ? '…' : <ArrowUp size={18} />}</button></div></form>
        </> : <div className="no-contact"><MessageCircle size={26} /><h3>Your community is here.</h3><p>Choose someone to start a conversation.</p></div>}
      </section>
    </div>
  );
}
