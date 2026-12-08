// The picked image already comes from the person's own gallery (the app's
// picker), so there is nothing to copy into it first.
export const useImageGalleryPicker = ({ onPick }) => ({
  isSaving: false,
  galleryProps: { onUpload: (image) => onPick(image.url) },
});
