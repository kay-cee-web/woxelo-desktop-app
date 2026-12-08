// The page never talks to the API: the app does (see ../host.js).
const refuse = () => Promise.reject(new Error('Not available here.'));
export default { get: refuse, post: refuse, put: refuse, patch: refuse, delete: refuse };
