// Opening the gallery opens the app's own image picker over the page.
import { useEffect, useRef } from 'react';
import { call } from '../host';

export default function ImageGallery({ onClose, onUpload }) {
  const asked = useRef(false);
  useEffect(() => {
    if (asked.current) return;
    asked.current = true;
    call('pickImage').then((url) => (url ? onUpload({ url }) : onClose()), onClose);
  }, [onClose, onUpload]);
  return null;
}
