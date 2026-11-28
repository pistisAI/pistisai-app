-- A Tailscale address registered in cloud_devices.capabilities.tailscale_ip
-- may belong to one active device only. The Tailscale relay uses it to decide
-- which user may reach which address (#1155).
CREATE UNIQUE INDEX IF NOT EXISTS idx_cloud_devices_tailscale_ip_active
  ON cloud_devices ((capabilities->>'tailscale_ip'))
  WHERE capabilities ? 'tailscale_ip' AND status <> 'revoked';
