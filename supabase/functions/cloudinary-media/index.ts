import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

async function sha1Hex(input: string): Promise<string> {
  const data = new TextEncoder().encode(input);
  const hashBuffer = await crypto.subtle.digest('SHA-1', data);
  return Array.from(new Uint8Array(hashBuffer))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function extractPublicId(imageUrl: string): string | null {
  let url: URL;
  try {
    url = new URL(imageUrl.trim());
  } catch {
    return null;
  }
  const host = url.hostname.toLowerCase();
  if (host !== 'cloudinary.com' && !host.endsWith('.cloudinary.com')) {
    return null;
  }
  const marker = '/image/upload/';
  const idx = url.pathname.indexOf(marker);
  if (idx === -1) return null;

  let rest = url.pathname.slice(idx + marker.length);
  // Strip optional version segment (e.g., v1700000000/) or leading transforms before v\d+/
  const versionMatch = rest.match(/(?:^|\/)v\d+\/(.+)$/);
  if (versionMatch) {
    rest = versionMatch[1];
  }
  // Strip file extension
  const dotIdx = rest.lastIndexOf('.');
  if (dotIdx !== -1) {
    rest = rest.slice(0, dotIdx);
  }
  return rest.length > 0 ? decodeURIComponent(rest) : null;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return jsonResponse({ error: 'Missing Authorization header' }, 401);
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const {
      data: { user },
      error: authError,
    } = await supabase.auth.getUser();
    if (authError || !user) {
      return jsonResponse({ error: 'Unauthorized' }, 401);
    }

    const cloudName = Deno.env.get('CLOUDINARY_CLOUD_NAME') ?? '';
    const apiKey = Deno.env.get('CLOUDINARY_API_KEY') ?? '';
    const apiSecret = Deno.env.get('CLOUDINARY_API_SECRET') ?? '';
    if (!cloudName || !apiKey || !apiSecret) {
      return jsonResponse({ error: 'Cloudinary secrets not configured' }, 500);
    }

    const body = await req.json();
    const action = body?.action;
    const timestamp = Math.floor(Date.now() / 1000);

    if (action === 'sign_upload') {
      const memberId = String(body?.member_id ?? '').trim();
      if (!memberId) {
        return jsonResponse({ error: 'member_id is required' }, 400);
      }

      const folder = 'lions_gym/members';
      const publicId = memberId;
      const toSign =
        `folder=${folder}&overwrite=true&public_id=${publicId}&timestamp=${timestamp}${apiSecret}`;
      const signature = await sha1Hex(toSign);

      return jsonResponse({
        cloud_name: cloudName,
        api_key: apiKey,
        timestamp,
        signature,
        folder,
        public_id: publicId,
        overwrite: true,
      });
    }

    if (action === 'delete') {
      const imageUrl = String(body?.image_url ?? '').trim();
      const publicId = extractPublicId(imageUrl);
      if (!publicId) {
        return jsonResponse({ error: 'Invalid Cloudinary image_url' }, 400);
      }

      const toSign = `public_id=${publicId}&timestamp=${timestamp}${apiSecret}`;
      const signature = await sha1Hex(toSign);

      const form = new URLSearchParams({
        public_id: publicId,
        api_key: apiKey,
        timestamp: String(timestamp),
        signature,
      });

      const resp = await fetch(
        `https://api.cloudinary.com/v1_1/${cloudName}/image/destroy`,
        { method: 'POST', body: form },
      );
      const result = await resp.json();
      if (!resp.ok) {
        return jsonResponse({ error: 'Cloudinary destroy failed', detail: result }, resp.status);
      }
      return jsonResponse({ ok: true, result });
    }

    return jsonResponse({ error: 'Unsupported action' }, 400);
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
