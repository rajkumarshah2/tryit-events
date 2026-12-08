-- =============================================================================
-- LUMIERE ATELIER EVENTS — COMPLETE POSTGRESQL + SUPABASE SCHEMA (10 TABLES)
-- Zero Online Payment Gateway — WhatsApp Booking Enquiry Architecture
-- =============================================================================

create extension if not exists "pgcrypto";

-- 1. admin_users (Linked to Supabase Auth auth.users)
create table if not exists public.admin_users (
  id uuid primary key references auth.users(id) on delete cascade,
  email text unique not null,
  full_name text not null,
  role text not null default 'admin' check (role in ('super_admin', 'admin', 'editor')),
  created_at timestamptz not null default now()
);

-- Helper function to check admin status safely in RLS policies
create or replace function public.is_admin()
returns boolean
language sql
security definer
stable
as $$
  select exists (
    select 1 from public.admin_users where id = auth.uid()
  );
$$;

-- 2. categories
create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text unique not null,
  description text,
  image_url text,
  display_order int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 3. subcategories
create table if not exists public.subcategories (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.categories(id) on delete cascade,
  name text not null,
  slug text unique not null,
  description text,
  cover_image_url text,
  gallery_urls text[] not null default '{}',
  available_designs text[] not null default '{}',
  customization_options text[] not null default '{}',
  display_order int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 4. services (Individual showcase designs/listings inside a subcategory)
create table if not exists public.services (
  id uuid primary key default gen_random_uuid(),
  subcategory_id uuid not null references public.subcategories(id) on delete cascade,
  title text not null,
  slug text unique not null,
  summary text,
  details text,
  image_urls text[] not null default '{}',
  is_featured boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- 5. packages (Informational display price or Price on Request — NO PAYMENTS)
create table if not exists public.packages (
  id uuid primary key default gen_random_uuid(),
  subcategory_id uuid not null references public.subcategories(id) on delete cascade,
  name text not null,
  description text,
  features text[] not null default '{}',
  image_url text,
  display_price text, -- Informational only, e.g. 'Starting ₹25,000'
  price_on_request boolean not null default true,
  is_popular boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 6. bookings (Customer enquiries — private, admin-only read/update/delete)
create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(),
  enquiry_code text unique not null default ('ENQ-' || to_char(now(), 'YYYYMMDD') || '-' || substr(gen_random_uuid()::text, 1, 4)),
  customer_name text not null,
  whatsapp_number text not null,
  alt_contact_number text,
  event_date date not null,
  event_time text not null,
  event_venue text not null,
  city text not null,
  guest_count int,
  estimated_budget text,
  additional_requirements text,
  reference_image_urls text[] not null default '{}',
  status text not null default 'New' check (status in ('New', 'Contacted', 'Discussion in Progress', 'Confirmed', 'Completed', 'Cancelled')),
  admin_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 7. booking_items (Supports multiple services per single enquiry)
create table if not exists public.booking_items (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings(id) on delete cascade,
  category_id uuid references public.categories(id) on delete set null,
  subcategory_id uuid references public.subcategories(id) on delete set null,
  package_id uuid references public.packages(id) on delete set null,
  category_name text not null,
  subcategory_name text not null,
  package_name text not null,
  created_at timestamptz not null default now()
);

-- 8. galleries
create table if not exists public.galleries (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category_id uuid references public.categories(id) on delete set null,
  description text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- 9. gallery_images
create table if not exists public.gallery_images (
  id uuid primary key default gen_random_uuid(),
  gallery_id uuid references public.galleries(id) on delete cascade,
  category_id uuid references public.categories(id) on delete set null,
  title text not null,
  caption text,
  media_url text not null,
  media_type text not null default 'image' check (media_type in ('image', 'video')),
  is_featured_homepage boolean not null default false,
  display_order int not null default 0,
  created_at timestamptz not null default now()
);

-- 10. website_settings (Singleton config editable from Admin Panel)
create table if not exists public.website_settings (
  id int primary key default 1 check (id = 1),
  business_name text not null default 'Lumière Atelier Events',
  logo_url text,
  whatsapp_number text not null default '919876543210',
  contact_number text not null default '+91 98765 43210',
  email text not null default 'concierge@lumiereatelier.in',
  business_address text not null default 'Studio 14, Palm Avenue, Bandra West, Mumbai',
  instagram_url text,
  facebook_url text,
  hero_headline text not null default 'We Turn Your Special Moments Into Beautiful Memories.',
  hero_subheading text not null default 'From dreamy decorations to unforgettable celebrations, we make every occasion extraordinary.',
  hero_image_urls text[] not null default '{}',
  updated_at timestamptz not null default now()
);

-- =============================================================================
-- ROW LEVEL SECURITY (RLS) POLICIES
-- =============================================================================
alter table public.admin_users enable row level security;
alter table public.categories enable row level security;
alter table public.subcategories enable row level security;
alter table public.services enable row level security;
alter table public.packages enable row level security;
alter table public.bookings enable row level security;
alter table public.booking_items enable row level security;
alter table public.galleries enable row level security;
alter table public.gallery_images enable row level security;
alter table public.website_settings enable row level security;

-- Public READ only active catalog & settings
create policy "Public read active categories" on public.categories for select using (is_active = true or public.is_admin());
create policy "Public read active subcategories" on public.subcategories for select using (is_active = true or public.is_admin());
create policy "Public read active services" on public.services for select using (is_active = true or public.is_admin());
create policy "Public read active packages" on public.packages for select using (is_active = true or public.is_admin());
create policy "Public read active galleries" on public.galleries for select using (is_active = true or public.is_admin());
create policy "Public read gallery images" on public.gallery_images for select using (true);
create policy "Public read website settings" on public.website_settings for select using (true);

-- Public INSERT only for new booking enquiries (NO public SELECT so customer privacy is enforced)
create policy "Public submit booking enquiry" on public.bookings for insert with check (true);
create policy "Public submit booking items" on public.booking_items for insert with check (true);

-- Admin FULL CRUD on all tables
create policy "Admin manage admin_users" on public.admin_users for all using (public.is_admin()) with check (public.is_admin());
create policy "Admin manage categories" on public.categories for all using (public.is_admin()) with check (public.is_admin());
create policy "Admin manage subcategories" on public.subcategories for all using (public.is_admin()) with check (public.is_admin());
create policy "Admin manage services" on public.services for all using (public.is_admin()) with check (public.is_admin());
create policy "Admin manage packages" on public.packages for all using (public.is_admin()) with check (public.is_admin());
create policy "Admin manage bookings" on public.bookings for all using (public.is_admin()) with check (public.is_admin());
create policy "Admin manage booking_items" on public.booking_items for all using (public.is_admin()) with check (public.is_admin());
create policy "Admin manage galleries" on public.galleries for all using (public.is_admin()) with check (public.is_admin());
create policy "Admin manage gallery_images" on public.gallery_images for all using (public.is_admin()) with check (public.is_admin());
create policy "Admin manage website_settings" on public.website_settings for all using (public.is_admin()) with check (public.is_admin());

-- =============================================================================
-- SEED DATA: 5 MAIN CATEGORIES, 34 SUBCATEGORIES & DEFAULT WEBSITE SETTINGS
-- =============================================================================
insert into public.website_settings (id) values (1) on conflict (id) do nothing;

insert into public.categories (name, slug, description, display_order) values
  ('Balloon Decoration', 'balloon-decoration', 'Luxury organic balloon installations, pastel garlands, acrylic plinths, and personalized neon backdrops.', 1),
  ('Flower Decoration', 'flower-decoration', 'Opulent fresh floral mandaps, cascading orchid stages, fragrant jasmine drapes, and reception styling.', 2),
  ('Wedding Photography', 'wedding-photography', 'Editorial candid storytelling, golden-hour pre-wedding films, maternity shoots, and 4K cinematic videography.', 3),
  ('Wedding Special Entries', 'wedding-special-entries', 'Cold pyro sparkler walkways, low-lying cloud fog, rose petal showers, and royal couple entries.', 4),
  ('DJ Systems', 'dj-systems', 'Concert-grade line-array sound, champagne-gold truss lighting, ambient uplights, and celebration DJs.', 5)
on conflict (slug) do nothing;

-- Seed all 34 Subcategories
with c as (select id, slug from public.categories)
insert into public.subcategories (category_id, name, slug, display_order)
select c.id, v.name, v.slug, v.ord
from c
join (values
  ('balloon-decoration', 'Birthday Party Decoration', 'birthday-party-decoration', 1),
  ('balloon-decoration', 'Anniversary Decoration', 'anniversary-decoration', 2),
  ('balloon-decoration', 'Engagement Decoration', 'engagement-decoration', 3),
  ('balloon-decoration', 'Baby Shower Decoration', 'baby-shower-decoration', 4),
  ('balloon-decoration', 'Name Ceremony Decoration', 'name-ceremony-decoration', 5),
  ('balloon-decoration', 'Home Decoration', 'home-decoration', 6),
  ('balloon-decoration', 'Haldi Balloon Decoration', 'haldi-balloon-decoration', 7),
  ('flower-decoration', 'Engagement Flower Decoration', 'engagement-flower-decoration', 1),
  ('flower-decoration', 'Haldi Flower Decoration', 'haldi-flower-decoration', 2),
  ('flower-decoration', 'Mehendi Flower Decoration', 'mehendi-flower-decoration', 3),
  ('flower-decoration', 'Wedding Flower Decoration', 'wedding-flower-decoration', 4),
  ('flower-decoration', 'Wedding Stage Flower Decoration', 'wedding-stage-flower-decoration', 5),
  ('flower-decoration', 'Mandap Flower Decoration', 'mandap-flower-decoration', 6),
  ('flower-decoration', 'Reception Flower Decoration', 'reception-flower-decoration', 7),
  ('wedding-photography', 'Wedding Photography', 'wedding-photography-service', 1),
  ('wedding-photography', 'Pre-Wedding Photography', 'pre-wedding-photography', 2),
  ('wedding-photography', 'Maternity Shoot', 'maternity-shoot', 3),
  ('wedding-photography', 'Baby Shoot', 'baby-shoot', 4),
  ('wedding-photography', 'Product Shoot', 'product-shoot', 5),
  ('wedding-photography', 'Cinematic Photography & Videography', 'cinematic-photography-videography', 6),
  ('wedding-special-entries', 'Bride Entry', 'bride-entry', 1),
  ('wedding-special-entries', 'Groom Entry', 'groom-entry', 2),
  ('wedding-special-entries', 'Couple Entry', 'couple-entry', 3),
  ('wedding-special-entries', 'Royal Entry', 'royal-entry', 4),
  ('wedding-special-entries', 'Cold Pyro Entry', 'cold-pyro-entry', 5),
  ('wedding-special-entries', 'Flower Shower Entry', 'flower-shower-entry', 6),
  ('wedding-special-entries', 'Special Effects Entry', 'special-effects-entry', 7),
  ('dj-systems', 'Wedding DJ', 'wedding-dj', 1),
  ('dj-systems', 'Birthday Party DJ', 'birthday-party-dj', 2),
  ('dj-systems', 'Engagement DJ', 'engagement-dj', 3),
  ('dj-systems', 'Haldi DJ', 'haldi-dj', 4),
  ('dj-systems', 'Mehendi DJ', 'mehendi-dj', 5),
  ('dj-systems', 'Sound System', 'sound-system', 6),
  ('dj-systems', 'Lighting & DJ Setup', 'lighting-dj-setup', 7)
) as v(cat_slug, name, slug, ord) on c.slug = v.cat_slug
on conflict (slug) do nothing;
