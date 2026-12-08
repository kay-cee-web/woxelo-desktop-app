// Click-to-edit for the desktop: the web builder's LiveCanvas (the preview built
// in the page, and the edit panel) with the app as its backend. What
// ReactWebBuilder.jsx and react-app-builder/[slug]/page.jsx do around it, the
// Flutter builder does; it sends its state here and gets the save status back.

import { useCallback, useEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { toast, Toaster } from 'sonner';
import PhonePreviewFrame from '@/app/(components)/PhonePreviewFrame';
import { LiveCanvas, useLiveBuilder } from '@/app/(components)/react-site/live/LiveBuilder';
import { useRuntime } from '@/app/(components)/react-site/live/runtime/runtimeStore';
import { useVisualEdit } from '@/app/(components)/react-site/live/visual-edit/visualEditStore';
import { useWorkbench } from '@/app/(components)/react-site/live/workbenchStore';
import { call, onHost, tell } from './host';

const api = {
  files: () => call('files'),
  saveFileWithReply: (_slug, path, content) => call('save', { path, content }),
  recordFrom: (data) => data?.site ?? data?.funnel ?? null,
};

const notify = (message) => toast.error(message, { duration: 15000 });

function Editor({ state }) {
  const { slug, site, busy, aiBusy, route, device, phone, isApp, model } = state;
  const onSite = useCallback(() => {}, []); // The app reads each save's answer itself.
  // "Ask AI": saves first and leaves Edit mode, as the builder's chat does.
  const beforeSend = useRef(null);
  const asking = useRef(false);
  const send = useCallback(async (text, chosen) => {
    asking.current = true;
    if (beforeSend.current && !(await beforeSend.current())) {
      asking.current = false;
      return { ok: false };
    }
    // The app closes this page as it takes the message.
    return call('send', { text, model: chosen });
  }, []);
  const live = useLiveBuilder({ slug, api, site, busy, aiBusy, onSite, send, notify });

  beforeSend.current = live.beforeSend;

  // Edit mode is why this page is open: on as soon as there is something to edit.
  const started = useRef(false);
  useEffect(() => {
    if (started.current || !live.loaded || !live.hasFiles) return;
    started.current = true;
    useVisualEdit.getState().setEnabled(true);
  }, [live.hasFiles, live.loaded]);

  // "Ask AI" turns it off on its own: then the app goes back to its preview.
  const enabled = useVisualEdit((s) => s.enabled);
  const wasEnabled = useRef(false);
  useEffect(() => {
    if (wasEnabled.current && !enabled && !asking.current) tell({ type: 'ended' });
    wasEnabled.current = enabled;
  }, [enabled]);

  const saving = useWorkbench((s) => s.saving);
  const unsaved = live.unsavedCount;
  const saveError = live.saveError?.message ?? '';
  useEffect(() => {
    tell({ type: 'status', unsaved, saving, saveError });
  }, [saveError, saving, unsaved]);

  const loadedRevision = useRuntime((s) => s.loadedRevision);
  useEffect(() => {
    if (loadedRevision > 0) tell({ type: 'drawn' });
  }, [loadedRevision]);

  return (
    <div className="h-full">
      <LiveCanvas
        route={route}
        device={isApp ? 'mobile' : device}
        model={model}
        hasFiles={live.hasFiles}
        frame={isApp
          ? (preview) => <PhonePreviewFrame deviceId={phone} showLabel={false} heightPct={0.95}>
            {/* Wider by a scrollbar, which the phone's edge then clips (PREVIEW_SCROLLBAR_CLIP). */}
            <div className="h-full max-w-none" style={{ width: 'calc(100% + 22px)' }}>{preview}</div>
          </PhonePreviewFrame>
          : undefined}
      />
    </div>
  );
}

/** Saves what's pending. `force` is the person pressing Save or leaving. */
const flush = async (id) => {
  const store = useWorkbench.getState();
  if (!store.saveError) await store.waitUntilSaved();
  const { saveError } = useWorkbench.getState();
  tell({ type: 'flushed', id, ok: !saveError, message: saveError?.message ?? '' });
};

function App() {
  const [state, setState] = useState(null);
  useEffect(() => {
    const stop = onHost((message) => {
      if (message.type === 'state') setState(message.state);
      if (message.type === 'flush') flush(message.id);
    });
    tell({ type: 'ready' });
    return stop;
  }, []);
  useEffect(() => {
    document.documentElement.classList.toggle('dark', Boolean(state?.dark));
  }, [state?.dark]);
  return (
    <>
      {state && <Editor state={state} />}
      <Toaster richColors position="top-right" theme={state?.dark ? 'dark' : 'light'} />
    </>
  );
}

createRoot(document.getElementById('root')).render(<App />);
