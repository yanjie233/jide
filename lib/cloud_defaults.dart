// Public distributions do not connect to a maintainer-owned service.
const defaultCloudServer = '';

// Keep the configured origin stable so credentials stay bound to that origin.
String resolveCloudServer(String value) => value;
