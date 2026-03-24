const express = require('express');

const app = express();
const PORT = process.env.PORT || 3000;
const VERSION = process.env.APP_VERSION || '1.0.0';

app.use(express.json());

app.get('/health', (req, res) => {
  res.status(200).json({
    status: 'healthy',
    version: VERSION,
    timestamp: new Date().toISOString(),
  });
});

app.get('/api/hello', (req, res) => {
  res.status(200).json({
    message: 'Hello from Platform Engineering!',
    version: VERSION,
    platform: 'PlatformOne — Jenkins + ArgoCD + Kubernetes',
  });
});

app.listen(PORT, () => {
  console.log(`[sample-api] Running on port ${PORT} | version ${VERSION}`);
});

module.exports = app;
