import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Fallback '*' is used only when ALLOWED_ORIGIN is not configured; set ALLOWED_ORIGIN in production.
const configuredOrigin = Deno.env.get('ALLOWED_ORIGIN')?.trim() ?? '';
const allowedOrigin = configuredOrigin || '*';
const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': allowedOrigin,
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  ...(configuredOrigin ? { Vary: 'Origin' } : {}),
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

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const MEMBER_FOLDER_PREFIX = 'lions_gym/members/';

function extractPublicId(
  imageUrl: string,
  expectedCloudName: string,
): string | null {
  let url: URL;
  try {
    url = new URL(imageUrl.trim());
  } catch {
    return null;
  }
  if (url.protocol !== 'https:' && url.protocol !== 'http:') {
    return null;
  }
  if (url.hostname.toLowerCase() !== 'res.cloudinary.com') {
    return null;
  }
  const uploadPrefix = `/${expectedCloudName}/image/upload/`;
  if (!url.pathname.startsWith(uploadPrefix)) {
    return null;
  }

  let rest = url.pathname.slice(uploadPrefix.length);
  // Strip optional leading transforms and version segment (e.g., v1700000000/)
  const versionMatch = rest.match(/(?:^|\/)v\d+\/(.+)$/);
  if (versionMatch) {
    rest = versionMatch[1];
  } else if (!rest.startsWith(MEMBER_FOLDER_PREFIX)) {
    // Handle transformed URLs without a version segment (e.g., c_fill,w_200/lions_gym/members/...)
    const folderIdx = rest.indexOf(`/${MEMBER_FOLDER_PREFIX}`);
    if (folderIdx !== -1) {
      rest = rest.slice(folderIdx + 1);
    }
  }
  // Strip file extension
  const dotIdx = rest.lastIndexOf('.');
  if (dotIdx !== -1) {
    rest = rest.slice(0, dotIdx);
  }
  if (!rest) return null;

  let decoded: string;
  try {
    decoded = decodeURIComponent(rest);
  } catch {
    return null;
  }
  if (
    !decoded.startsWith(MEMBER_FOLDER_PREFIX) ||
    decoded.includes('..') ||
    decoded.length <= MEMBER_FOLDER_PREFIX.length
  ) {
    return null;
  }
  return decoded;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'Method Not Allowed' }, 405);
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

    let body: Record<string, unknown>;
    try {
      const parsed = await req.json();
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return jsonResponse({ error: 'Invalid JSON request body' }, 400);
      }
      body = parsed as Record<string, unknown>;
    } catch {
      return jsonResponse({ error: 'Invalid JSON request body' }, 400);
    }

    const action = body.action;
    const timestamp = Math.floor(Date.now() / 1000);

    if (action === 'sign_upload') {
      const memberId = String(body.member_id ?? '').trim();
      if (!UUID_REGEX.test(memberId)) {
        return jsonResponse({ error: 'member_id must be a valid UUID' }, 400);
      }

      const folder = 'lions_gym/members';
      const publicId = memberId;
      const toSign =
        `folder=${folder}&invalidate=true&overwrite=true&public_id=${publicId}&timestamp=${timestamp}${apiSecret}`;
      const signature = await sha1Hex(toSign);

      return jsonResponse({
        cloud_name: cloudName,
        api_key: apiKey,
        timestamp,
        signature,
        folder,
        public_id: publicId,
        overwrite: true,
        invalidate: true,
      });
    }

    if (action === 'delete') {
      const imageUrl = String(body.image_url ?? '').trim();
      const publicId = extractPublicId(imageUrl, cloudName);
      if (!publicId) {
        return jsonResponse({ error: 'Invalid Cloudinary image_url' }, 400);
      }

      const toSign =
        `invalidate=true&public_id=${publicId}&timestamp=${timestamp}${apiSecret}`;
      const signature = await sha1Hex(toSign);

      const form = new URLSearchParams({
        public_id: publicId,
        invalidate: 'true',
        api_key: apiKey,
        timestamp: String(timestamp),
        signature,
      });

      const resp = await fetch(
        `https://api.cloudinary.com/v1_1/${cloudName}/image/destroy`,
        { method: 'POST', body: form },
      );
      const rawText = await resp.text();
      let parsed: Record<string, unknown> | null = null;
      try {
        const candidate = JSON.parse(rawText);
        if (candidate && typeof candidate === 'object' && !Array.isArray(candidate)) {
          parsed = candidate as Record<string, unknown>;
        }
      } catch {
        // Upstream returned a non-JSON response
      }

      if (!resp.ok) {
        console.error('Cloudinary destroy failed:', resp.status, rawText);
        return jsonResponse(
          { error: 'Cloudinary destroy failed' },
          resp.status >= 500 ? 502 : 400,
        );
      }

      if (!parsed) {
        console.error('Cloudinary destroy returned non-JSON 2xx response:', resp.status, rawText);
        return jsonResponse({ error: 'Invalid response from Cloudinary' }, 502);
      }

      return jsonResponse({
        ok: true,
        result: typeof parsed.result === 'string' ? parsed.result : 'ok',
      });
    }

    return jsonResponse({ error: 'Unsupported action' }, 400);
  } catch (err) {
    console.error('cloudinary-media error:', err);
    return jsonResponse({ error: 'Internal server error' }, 500);
  }
});
