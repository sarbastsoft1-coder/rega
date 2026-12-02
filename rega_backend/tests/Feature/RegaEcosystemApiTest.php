<?php

namespace Tests\Feature;

use App\Models\DriverProfile;
use App\Models\Order;
use App\Models\Store;
use Database\Seeders\DatabaseSeeder;
use Database\Seeders\DemoDataSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Tests\TestCase;

class RegaEcosystemApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Cache::flush(); // reset named rate-limiter counters between tests
        // Infrastructure + optional fake marketplace data for API coverage.
        $this->seed(DatabaseSeeder::class);
        $this->seed(DemoDataSeeder::class);
    }

    private function registerCustomer(string $name, string $phone, string $password = 'secret123'): string
    {
        $created = $this->postJson('/api/v1/auth/register', [
            'name' => $name,
            'phone' => $phone,
            'password' => $password,
        ])->assertCreated()
            ->assertJsonPath('data.user.role', 'customer');

        $token = $created->json('data.token');
        $this->assertNotEmpty($token);

        return $token;
    }

    private function asBearer(string $token): self
    {
        $this->app['auth']->forgetGuards();
        return $this->withToken($token);
    }

    private function asGuest(): self
    {
        $this->app['auth']->forgetGuards();
        $this->withoutToken();

        return $this;
    }

    public function test_health_and_public_bootstrap_work_on_postgresql(): void
    {
        $this->getJson('/api/health')
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('database', 'PostgreSQL')
            ->assertJsonPath('db_connected', true);

        $boot = $this->getJson('/api/v1/public/bootstrap')
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->assertCount(9, $boot->json('data.neighborhoods'));
        $this->assertCount(9, $boot->json('data.categories'));
        $this->assertNotEmpty($boot->json('data.stores'));
        $this->assertEquals('0750 000 9372', $boot->json('data.settings.driver_hotline'));

        $homeCats = $this->getJson('/api/v1/public/categories')
            ->assertOk()
            ->assertJsonPath('success', true);
        $this->assertCount(8, $homeCats->json('data'));
        $this->assertTrue(collect($homeCats->json('data'))->every(fn ($c) => $c['is_featured_home'] === true));

        $contacts = $this->getJson('/api/v1/public/support-contacts')
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->assertNotEmpty($contacts->json('data.whatsapp_number'));
        $this->assertNotEmpty($contacts->json('data.telegram_username'));
        $this->assertNotEmpty($contacts->json('data.support_phone'));
    }

    public function test_admin_can_crud_home_categories(): void
    {
        $adminToken = $this->postJson('/api/v1/auth/login', [
            'email' => 'admin@rega.iq',
            'password' => 'password123',
        ])->json('data.token');

        $created = $this->withToken($adminToken)->postJson('/api/v1/admin/categories', [
            'name_ku' => 'بەشی تاقیکردنەوە',
            'name_ar' => 'قسم تجريبي',
            'name_en' => 'Test Category',
            'is_featured_home' => true,
            'is_active' => true,
            'sort_order' => 99,
        ])->assertCreated();

        $id = $created->json('data.id');
        $this->assertNotEmpty($id);
        $this->assertNull($created->json('data.image_url'));

        $this->withToken($adminToken)->putJson("/api/v1/admin/categories/{$id}", [
            'name_ku' => 'بەشی نوێکراو',
            'image_url' => 'https://example.com/cat.jpg',
            'secondary_image_url' => 'https://example.com/cat-sec.jpg',
            'sort_order' => 50,
        ])->assertOk()
            ->assertJsonPath('data.name_ku', 'بەشی نوێکراو')
            ->assertJsonPath('data.secondary_image_url', 'https://example.com/cat-sec.jpg');

        $this->withToken($adminToken)->deleteJson("/api/v1/admin/categories/{$id}")
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->getJson('/api/v1/public/categories?featured_home=1')
            ->assertOk();
    }

    public function test_admin_auth_dashboard_and_rbac_protection(): void
    {
        // Admin login via phone
        $login = $this->postJson('/api/v1/auth/login', [
            'identifier' => '07700000001',
            'password' => 'password123',
            'role_filter' => 'admin',
        ])->assertOk();

        $adminToken = $login->json('data.token');
        $this->assertNotEmpty($adminToken);

        // Dashboard overview
        $dash = $this->asBearer($adminToken)
            ->getJson('/api/v1/admin/dashboard?days=7')
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->assertGreaterThan(0, $dash->json('data.kpis.total_gmv'));
        $this->assertGreaterThan(0, $dash->json('data.kpis.platform_commission_earned'));
        $this->assertCount(7, $dash->json('data.revenue_chart'));
        $this->assertNotEmpty($dash->json('data.fleet_radar.stores'));
        $this->assertNotEmpty($dash->json('data.fleet_radar.drivers'));

        // Customer cannot access admin routes (account is created only after WhatsApp OTP).
        $custToken = $this->registerCustomer('کڕیاری تاقیکردنەوە', '07709998877');

        $this->asBearer($custToken)
            ->getJson('/api/v1/admin/dashboard')
            ->assertForbidden();
    }

    public function test_admin_onboards_vendor_store_and_driver_kyc_workflow(): void
    {
        $adminToken = $this->postJson('/api/v1/auth/login', [
            'email' => 'admin@rega.iq',
            'password' => 'password123',
        ])->json('data.token');

        $catId = $this->withToken($adminToken)->getJson('/api/v1/admin/categories')->json('data.0.id');
        $zoneId = $this->withToken($adminToken)->getJson('/api/v1/admin/neighborhoods')->json('data.0.id');

        // Provision new vendor store
        $storeRes = $this->withToken($adminToken)->postJson('/api/v1/admin/stores', [
            'name_ku' => 'چێشتخانەی گەرمیانی نوێ',
            'name_en' => 'New Garmian Grill',
            'category_id' => $catId,
            'neighborhood_id' => $zoneId,
            'phone' => '07508887766',
            'address_ku' => 'کەلار - گەڕەکی زانکۆ',
            'commission_rate' => 15.0,
            'owner_name' => 'هێمن عەزیز',
            'owner_phone' => '07508887766',
            'owner_password' => 'vendorpass',
        ])->assertCreated();

        $newStoreId = $storeRes->json('data.id');
        $this->assertEquals(15.0, $storeRes->json('data.commission_rate'));

        // Newly provisioned vendor can immediately log in to Vendor App API
        $vendorLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07508887766',
            'password' => 'vendorpass',
            'role_filter' => 'vendor',
        ])->assertOk();

        $this->assertEquals($newStoreId, $vendorLogin->json('data.user.owned_store.id'));

        // Onboard unverified driver and approve all 4 KYC docs
        $driverRes = $this->withToken($adminToken)->postJson('/api/v1/admin/drivers', [
            'name' => 'دانا کەمال',
            'phone' => '07712223344',
            'password' => 'driverpass',
            'motor_type' => 'Honda Wave 110',
            'plate_number' => 'S-99881-24',
            'is_verified' => false,
        ])->assertCreated();

        $driverProfileId = $driverRes->json('data.id');
        $docs = $driverRes->json('data.documents');
        $this->assertCount(4, $docs);
        $this->assertFalse($driverRes->json('data.is_verified'));

        $listed = $this->withToken($adminToken)
            ->getJson("/api/v1/admin/drivers/{$driverProfileId}/documents")
            ->assertOk()
            ->json('data');
        $this->assertCount(4, $listed);

        $firstDocId = $docs[0]['id'];
        $fake = \Illuminate\Http\UploadedFile::fake()->create('national-id.pdf', 120, 'application/pdf');
        $uploadRes = $this->withToken($adminToken)
            ->post("/api/v1/admin/driver-documents/{$firstDocId}/upload", [
                'file' => $fake,
                'document_number' => 'NID-EDIT-100',
                'status' => 'pending',
            ], ['Accept' => 'application/json'])
            ->assertOk();
        $this->assertNotEmpty($uploadRes->json('data.file_url'));
        $this->assertEquals('NID-EDIT-100', $uploadRes->json('data.document_number'));

        $this->withToken($adminToken)
            ->patchJson("/api/v1/admin/driver-documents/{$firstDocId}", [
                'document_number' => 'NID-EDIT-200',
                'status' => 'pending',
            ])
            ->assertOk()
            ->assertJsonPath('data.document_number', 'NID-EDIT-200');

        foreach ($docs as $doc) {
            $this->withToken($adminToken)
                ->patchJson("/api/v1/admin/driver-documents/{$doc['id']}/verify", [
                    'status' => 'verified',
                ])->assertOk();
        }

        $this->assertTrue(DriverProfile::findOrFail($driverProfileId)->is_verified);
    }

    public function test_complete_end_to_end_order_lifecycle_with_dual_pins_and_financial_settlement(): void
    {
        $adminToken = $this->postJson('/api/v1/auth/login', [
            'email' => 'admin@rega.iq',
            'password' => 'password123',
        ])->json('data.token');

        $vendorToken = $this->postJson('/api/v1/auth/login', [
            'phone' => '07701112233', // Mam Rashid store owner
            'password' => 'password123',
        ])->json('data.token');

        $driverLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07501234567', // Rawand Karim (RA-884)
            'password' => 'password123',
        ])->assertOk();
        $driverToken = $driverLogin->json('data.token');
        $driverUserId = $driverLogin->json('data.user.id');

        $custLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07703331122',
            'password' => 'password123',
        ])->assertOk();
        $custToken = $custLogin->json('data.token');

        $store = Store::where('slug', 'mam-rashid')->with('products')->firstOrFail();
        $storeWalletBefore = (int) $store->wallet_balance;
        $driverProfileBefore = DriverProfile::where('user_id', $driverUserId)->firstOrFail();
        $driverWalletBefore = (int) $driverProfileBefore->wallet_balance;
        $driverCodBefore = (int) $driverProfileBefore->cash_collected_hand;

        $product = $store->products->first();

        // 1. Customer places order with REGA5 coupon (2,000 IQD off >= 10,000 IQD)
        $orderRes = $this->asBearer($custToken)->postJson('/api/v1/customer/orders', [
            'store_id' => $store->id,
            'delivery_address' => 'گەڕەکی شەهیدان - نزیک قوتابخانە',
            'coupon_code' => 'REGA5',
            'driver_tip' => 500,
            'items' => [
                ['product_id' => $product->id, 'quantity' => 2],
            ],
        ])->assertCreated();

        $orderId = $orderRes->json('data.id');
        $orderModel = Order::findOrFail($orderId);
        $this->assertEquals(2000, $orderModel->discount_amount);

        // 2. Admin assigns driver
        $this->asBearer($adminToken)
            ->postJson("/api/v1/admin/orders/{$orderId}/assign-driver", [
                'driver_id' => $driverUserId,
            ])->assertOk();

        // 3. Vendor accepts & marks ready
        $this->asBearer($vendorToken)->postJson("/api/v1/vendor/orders/{$orderId}/accept")->assertOk();
        $this->asBearer($vendorToken)->postJson("/api/v1/vendor/orders/{$orderId}/ready")->assertOk();

        // 4. Vendor handover (no PIN required)
        $this->asBearer($vendorToken)
            ->postJson("/api/v1/vendor/orders/{$orderId}/handover")
            ->assertOk()
            ->assertJsonPath('data.status', 'picked_up');

        // 4b. Cancel-request requires ownership
        $foreignOrder = Order::query()
            ->where(function ($q) use ($driverUserId) {
                $q->whereNull('driver_id')->orWhere('driver_id', '!=', $driverUserId);
            })
            ->whereNotIn('status', ['delivered', 'cancelled', 'rejected'])
            ->first();
        if ($foreignOrder) {
            $this->asBearer($driverToken)
                ->postJson("/api/v1/driver/orders/{$foreignOrder->id}/cancel-request", [
                    'reason' => 'ownership probe',
                ])
                ->assertForbidden();
        }

        // 5. Illegal FSM jump rejected; legal picked_up → on_the_way → arrived_customer
        $this->asBearer($driverToken)
            ->patchJson("/api/v1/driver/orders/{$orderId}/status", ['driver_status' => 'arrived_customer'])
            ->assertStatus(422);

        $this->asBearer($driverToken)
            ->patchJson("/api/v1/driver/orders/{$orderId}/status", ['driver_status' => 'on_the_way'])
            ->assertOk();

        $this->asBearer($driverToken)
            ->patchJson("/api/v1/driver/orders/{$orderId}/status", ['driver_status' => 'arrived_customer'])
            ->assertOk();

        $orderModel->refresh();
        $this->asBearer($driverToken)
            ->postJson("/api/v1/driver/orders/{$orderId}/verify-delivery", [
                'delivery_pin' => '0000',
            ])
            ->assertStatus(422);

        $this->asBearer($driverToken)
            ->postJson("/api/v1/driver/orders/{$orderId}/verify-delivery", [
                'delivery_pin' => $orderModel->delivery_pin,
            ])
            ->assertOk()
            ->assertJsonPath('data.status', 'delivered');

        // 6. Verify atomic PostgreSQL financial ledger updates
        $store->refresh();
        $driverProfileAfter = DriverProfile::where('user_id', $driverUserId)->firstOrFail();

        $this->assertEquals($storeWalletBefore + $orderModel->vendor_net_amount, (int) $store->wallet_balance);
        $this->assertEquals($driverWalletBefore + $orderModel->driver_total_earning, (int) $driverProfileAfter->wallet_balance);
        $this->assertEquals($driverCodBefore + $orderModel->total_amount, (int) $driverProfileAfter->cash_collected_hand);

        // 7. Admin collects COD cash from driver & updates platform settings
        $this->asBearer($adminToken)->postJson('/api/v1/admin/payouts', [
            'recipient_type' => 'driver',
            'direction' => 'cod_collection_from_driver',
            'user_id' => $driverUserId,
            'amount' => $orderModel->total_amount,
            'payment_method' => 'cash',
            'status' => 'completed',
        ])->assertCreated();

        $driverProfileAfter->refresh();
        $this->assertEquals($driverCodBefore, (int) $driverProfileAfter->cash_collected_hand);

        $this->asBearer($adminToken)->putJson('/api/v1/admin/settings', [
            'settings' => [
                'default_commission_rate' => 14,
            ],
        ])->assertOk()->assertJsonPath('data.default_commission_rate', 14);
    }

    public function test_second_by_second_live_telemetry_sync_and_pin_delivery(): void
    {
        $store = Store::with('products')->firstOrFail();
        $product = $store->products->firstOrFail();

        // 1. Place a real order first — telemetry register must not invent fake sessions
        $customerToken = $this->postJson('/api/v1/auth/login', [
            'phone' => '07703331122',
            'password' => 'password123',
        ])->assertOk()->json('data.token');

        $placed = $this->withToken($customerToken)->postJson('/api/v1/public/orders', [
            'store_id' => $store->id,
            'customer_name' => 'ئاراس ڕەحمان',
            'customer_phone' => '07703331122',
            'delivery_address' => 'گەڕەکی زانکۆ - کۆڵانی ١٢',
            'delivery_lat' => 34.6918,
            'delivery_lng' => 45.3270,
            'items' => [
                ['product_id' => $product->id, 'quantity' => 1],
            ],
        ])->assertCreated();

        $orderRef = $placed->json('data.order_number');
        $deliveryPin = $placed->json('data.delivery_pin');
        $this->assertNotEmpty($orderRef);
        $this->assertNotEmpty($deliveryPin);

        // Fake / unknown refs are rejected
        $this->postJson('/api/v1/live-telemetry/register', [
            'order_ref' => 'RA-FAKE-999',
            'delivery_pin' => '1234',
        ])->assertNotFound();

        // Register requires ownership proof (PIN)
        $this->postJson('/api/v1/live-telemetry/register', [
            'order_ref' => $orderRef,
            'store_name' => $store->name_ku,
            'store_lat' => 34.6836,
            'store_lng' => 45.3189,
            'customer_name' => 'ئاراس ڕەحمان',
            'customer_address' => 'گەڕەکی زانکۆ - کۆڵانی ١٢',
            'customer_lat' => 34.6918,
            'customer_lng' => 45.3270,
            'delivery_pin' => '0000',
        ])->assertForbidden();

        $reg = $this->postJson('/api/v1/live-telemetry/register', [
            'order_ref' => $orderRef,
            'store_name' => $store->name_ku,
            'store_lat' => 34.6836,
            'store_lng' => 45.3189,
            'customer_name' => 'ئاراس ڕەحمان',
            'customer_address' => 'گەڕەکی زانکۆ - کۆڵانی ١٢',
            'customer_lat' => 34.6918,
            'customer_lng' => 45.3270,
            'delivery_pin' => $deliveryPin,
            'total_amount' => 21000,
        ])->assertCreated();

        $this->assertEquals($orderRef, $reg->json('data.order_ref'));
        // Public payloads must not leak delivery_pin
        $this->assertNull($reg->json('data.delivery_pin'));

        $driverLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07501234567',
            'password' => 'password123',
            'role_filter' => 'driver',
        ])->assertOk();
        $driverToken = $driverLogin->json('data.token');
        $this->assertNotEmpty($driverToken);

        $adminLogin = $this->postJson('/api/v1/auth/login', [
            'email' => 'admin@rega.iq',
            'password' => 'password123',
        ])->assertOk();
        $adminToken = $adminLogin->json('data.token');
        $this->assertNotEmpty($adminToken);

        $orderId = $placed->json('data.id');
        $driverUserId = DriverProfile::where('driver_code', 'RA-884')->value('user_id')
            ?? DriverProfile::firstOrFail()->user_id;

        $this->asBearer($adminToken)->postJson("/api/v1/admin/orders/{$orderId}/assign-driver", [
            'driver_id' => $driverUserId,
        ])->assertOk();

        // Unauthenticated push must be rejected
        $this->asGuest()->postJson('/api/v1/live-telemetry/' . $orderRef, [
            'driver_lat' => 34.6875,
            'driver_lng' => 45.3228,
        ])->assertUnauthorized();

        // latest-active is admin-only (no public fleet leak)
        $this->asGuest()->getJson('/api/v1/live-telemetry/latest-active')
            ->assertNotFound();
        $this->asBearer($adminToken)->getJson('/api/v1/admin/live-telemetry/latest-active')
            ->assertOk()
            ->assertJsonPath('data.order_ref', $orderRef);

        // 2. Driver pushes authenticated telemetry ticks (GPS only — status not client-spoofable)
        $this->asBearer($driverToken)->postJson('/api/v1/live-telemetry/' . $orderRef, [
            'driver_lat' => 34.6875,
            'driver_lng' => 45.3228,
            'driver_heading' => 48.5,
            'driver_speed_kmh' => 36.2,
            'eta_seconds' => 64,
            'distance_remaining_meters' => 540,
            'progress_permille' => 680,
        ])->assertOk();

        // 3. Strangers cannot open the live map. The customer who owns the order can.
        $this->getJson('/api/v1/live-telemetry/' . $orderRef)->assertForbidden();

        $poll = $this->withToken($customerToken)->getJson('/api/v1/live-telemetry/' . $orderRef)
            ->assertOk()
            ->assertJsonPath('data.eta_seconds', 64)
            ->assertJsonPath('data.distance_remaining_meters', 540)
            ->assertJsonPath('data.driver.is_live_captain', true);

        $this->assertEqualsWithDelta(34.6875, $poll->json('data.driver.lat'), 0.0001);
        $this->assertSame($deliveryPin, $poll->json('data.delivery_pin'));
        $this->assertNull($poll->json('data.handover_pin'));

        // 4. Unauth / wrong PIN rejected; correct PIN completes delivery
        $this->asGuest()->postJson('/api/v1/live-telemetry/' . $orderRef . '/verify-pin', [
            'delivery_pin' => $deliveryPin,
        ])->assertUnauthorized();

        $this->asBearer($driverToken)->postJson('/api/v1/live-telemetry/' . $orderRef . '/verify-pin', [
            'delivery_pin' => '0000',
        ])->assertStatus(422);

        $this->asBearer($driverToken)->postJson('/api/v1/live-telemetry/' . $orderRef . '/verify-pin', [
            'delivery_pin' => $deliveryPin,
        ])
            ->assertOk()
            ->assertJsonPath('data.status', 'delivered')
            ->assertJsonPath('data.eta_seconds', 0);
    }

    public function test_public_customer_orders_require_customer_token(): void
    {
        $this->getJson('/api/v1/public/customer-orders')
            ->assertUnauthorized();

        $this->getJson('/api/v1/public/customer-orders?phone=07703331122')
            ->assertUnauthorized();

        $token = $this->postJson('/api/v1/auth/login', [
            'phone' => '07703331122',
            'password' => 'password123',
        ])->assertOk()->json('data.token');

        $this->withToken($token)
            ->getJson('/api/v1/public/customer-orders')
            ->assertOk()
            ->assertJsonPath('success', true);
    }

    public function test_three_admin_ecosystem_parts_and_public_customer_order_sync(): void
    {
        $adminToken = $this->postJson('/api/v1/auth/login', [
            'email' => 'admin@rega.iq',
            'password' => 'password123',
        ])->assertOk()->json('data.token');

        // 1. Verify Admin 3 Core Ecosystem Parts (Vendor / Customer / Delivery)
        $hubs = $this->asBearer($adminToken)
            ->getJson('/api/v1/admin/ecosystem-hubs')
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->assertNotEmpty($hubs->json('data.vendor_part.stores'));
        $this->assertGreaterThan(0, $hubs->json('data.vendor_part.kpis.total_stores'));
        $this->assertNotEmpty($hubs->json('data.customer_part.vip_customers'));
        $this->assertGreaterThan(0, $hubs->json('data.customer_part.kpis.total_customers'));
        $this->assertNotEmpty($hubs->json('data.delivery_part.drivers'));
        $this->assertGreaterThan(0, $hubs->json('data.delivery_part.kpis.total_drivers'));

        // 2. Admin creates a live order from Customer Hub -> handover & delivery (no PIN)
        $store = Store::with('products')->firstOrFail();
        $product = $store->products->firstOrFail();

        $adminCreated = $this->asBearer($adminToken)->postJson('/api/v1/admin/orders', [
            'store_id' => $store->id,
            'customer_name' => 'هێرش مەحموود',
            'customer_phone' => '07705554433',
            'delivery_address' => 'گەڕەکی زانکۆ - کەلار',
            'delivery_lat' => 34.6950,
            'delivery_lng' => 45.3280,
            'items' => [
                ['product_id' => $product->id, 'quantity' => 2],
            ],
        ])->assertCreated();

        $orderId = $adminCreated->json('data.id');

        $this->asBearer($adminToken)
            ->postJson("/api/v1/admin/orders/{$orderId}/verify-handover")
            ->assertOk()
            ->assertJsonPath('data.status', 'picked_up');

        $adminOrder = Order::findOrFail($orderId);
        $this->asBearer($adminToken)
            ->postJson("/api/v1/admin/orders/{$orderId}/verify-delivery", [
                'delivery_pin' => $adminOrder->delivery_pin,
            ])
            ->assertOk()
            ->assertJsonPath('data.status', 'delivered');

        // 3. Logged-in customer places an order and can read only their own history
        $customerToken = $this->postJson('/api/v1/auth/login', [
            'phone' => '07703331122',
            'password' => 'password123',
        ])->assertOk()->json('data.token');

        $pubOrder = $this->withToken($customerToken)->postJson('/api/v1/public/orders', [
            'store_id' => $store->id,
            'store_name' => $store->name_ku,
            'neighborhood_name' => 'گەڕەکی زانکۆ',
            'customer_name' => 'سەربەست عەلی',
            'customer_phone' => '07703331122',
            'delivery_address' => 'گەڕەکی زانکۆ - شاری کەلار',
            'delivery_lat' => 34.7010,
            'delivery_lng' => 45.3315,
            'delivery_fee' => 1000,
            'items' => [
                [
                    'product_id' => $product->id,
                    'name' => $product->name_ku,
                    'quantity' => 1,
                    'price' => $product->effectivePrice(),
                ],
            ],
        ])->assertCreated();

        $pubOrderNumber = $pubOrder->json('data.order_number');
        $this->assertNotEmpty($pubOrderNumber);

        $this->getJson('/api/v1/public/customer-orders?phone=07703331122')
            ->assertUnauthorized();

        $custOrders = $this->withToken($customerToken)
            ->getJson('/api/v1/public/customer-orders')
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->assertNotEmpty($custOrders->json('data'));
    }

    public function test_vendor_mark_ready_auto_finds_nearest_driver_and_sends_order(): void
    {
        $vendorLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07701112233', // Mam Rashid store owner
            'password' => 'password123',
        ])->assertOk();
        $vendorToken = $vendorLogin->json('data.token');

        // Ensure driver RA-884 is online with location
        $driverLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07501234567', // Rawand Karim
            'password' => 'password123',
        ])->assertOk();
        $driverToken = $driverLogin->json('data.token');

        $this->withToken($driverToken)->patchJson('/api/v1/driver/status', ['is_online' => true])->assertOk();
        $this->withToken($driverToken)->patchJson('/api/v1/driver/location', [
            'lat' => 34.6840,
            'lng' => 45.3195,
        ])->assertOk();

        // Customer places order without pre-assigned driver
        $custLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07703331122',
            'password' => 'password123',
        ])->assertOk();
        $custToken = $custLogin->json('data.token');

        $store = Store::where('slug', 'mam-rashid')->with('products')->firstOrFail();
        $product = $store->products->firstOrFail();

        $orderRes = $this->asBearer($custToken)->postJson('/api/v1/customer/orders', [
            'store_id' => $store->id,
            'delivery_address' => 'گەڕەکی زانکۆ - کەلار',
            'items' => [
                ['product_id' => $product->id, 'quantity' => 1],
            ],
        ])->assertCreated();

        $orderId = $orderRes->json('data.id');

        // Unset driver if any to test automatic nearest driver matching
        Order::where('id', $orderId)->update(['driver_id' => null, 'driver_status' => 'unassigned']);

        // Vendor accepts order
        $this->asBearer($vendorToken)->postJson("/api/v1/vendor/orders/{$orderId}/accept")->assertOk();

        // Vendor marks order ready / clicks ready for driver -> auto finds nearest driver & sends order
        $readyRes = $this->asBearer($vendorToken)
            ->postJson("/api/v1/vendor/orders/{$orderId}/ready")
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->assertNotNull($readyRes->json('data.driver_id'));
        $this->assertEquals('ready', $readyRes->json('data.status'));
        $this->assertEquals('driver_assigned', $readyRes->json('data.driver_status'));

        // Verify driver now sees this order in driver active-order endpoint
        $driverActiveRes = $this->asBearer($driverToken)
            ->getJson('/api/v1/driver/orders/active')
            ->assertOk();

        $this->assertEquals($orderId, $driverActiveRes->json('data.id'));

        // Test explicit vendor dispatch endpoint as well
        $dispatchRes = $this->asBearer($vendorToken)
            ->postJson("/api/v1/vendor/orders/{$orderId}/dispatch-driver")
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->assertNotNull($dispatchRes->json('data.driver.id'));
    }

    public function test_customer_password_reset_otp_flow(): void
    {
        $phone = '07703331122';

        if (! config('app.debug')) {
            $this->markTestSkipped('APP_DEBUG required for OTP in tests without SMS webhook.');
        }

        $request = $this->postJson('/api/v1/auth/password-reset/request-otp', [
            'phone' => $phone,
        ])->assertOk()
            ->assertJsonPath('success', true);

        $otp = $request->json('data.debug_otp');
        $this->assertNotEmpty($otp);

        $this->postJson('/api/v1/auth/password-reset/confirm', [
            'phone' => $phone,
            'otp' => $otp,
            'new_password' => 'newpass456',
        ])->assertOk()
            ->assertJsonPath('success', true);

        $this->postJson('/api/v1/auth/login', [
            'identifier' => $phone,
            'password' => 'newpass456',
        ])->assertOk();

        // Old password should fail
        $this->postJson('/api/v1/auth/login', [
            'identifier' => $phone,
            'password' => 'password123',
        ])->assertUnauthorized();
    }

    public function test_customer_register_then_password_login(): void
    {
        $phone = '07708887766';

        $this->postJson('/api/v1/auth/register', [
            'name' => 'کڕیاری تاقیکردنەوە',
            'phone' => $phone,
            'password' => 'secret123',
        ])->assertCreated()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.user.phone', $phone)
            ->assertJsonPath('data.user.name', 'کڕیاری تاقیکردنەوە')
            ->assertJsonPath('data.user.role', 'customer')
            ->assertJsonStructure(['data' => ['token', 'user']]);

        $this->postJson('/api/v1/auth/login', [
            'identifier' => $phone,
            'password' => 'secret123',
            'role_filter' => 'customer',
        ])->assertOk()
            ->assertJsonPath('success', true);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'کڕیاری تاقیکردنەوە',
            'phone' => $phone,
            'password' => 'secret123',
        ])->assertStatus(422);
    }

    public function test_vendor_product_lands_on_same_store_for_admin_and_customer(): void
    {
        $adminToken = $this->postJson('/api/v1/auth/login', [
            'email' => 'admin@rega.iq',
            'password' => 'password123',
        ])->json('data.token');

        $catId = $this->withToken($adminToken)->getJson('/api/v1/admin/categories')->json('data.0.id');
        $zoneId = $this->withToken($adminToken)->getJson('/api/v1/admin/neighborhoods')->json('data.0.id');

        $storeRes = $this->withToken($adminToken)->postJson('/api/v1/admin/stores', [
            'name_ku' => 'فرۆشگای تاقیکردنەوە',
            'name_en' => 'Visibility Test Store',
            'category_id' => $catId,
            'neighborhood_id' => $zoneId,
            'phone' => '07509991122',
            'address_ku' => 'کەلار',
            'owner_name' => 'فرۆشیار تاقیکردنەوە',
            'owner_phone' => '07509991122',
            'owner_password' => 'vendorpass',
            'is_approved' => true,
        ])->assertCreated();

        $storeId = $storeRes->json('data.id');

        // Same owner phone must update the existing store — not create a sibling.
        $reuseRes = $this->withToken($adminToken)->postJson('/api/v1/admin/stores', [
            'name_ku' => 'فرۆشگای تاقیکردنەوە نوێکراو',
            'name_en' => 'Visibility Test Store Updated',
            'category_id' => $catId,
            'neighborhood_id' => $zoneId,
            'phone' => '07509991122',
            'address_ku' => 'کەلار - نوێ',
            'owner_name' => 'فرۆشیار تاقیکردنەوە',
            'owner_phone' => '07509991122',
            'owner_password' => 'vendorpass',
            'is_approved' => true,
        ])->assertOk();

        $this->assertEquals($storeId, $reuseRes->json('data.id'));
        $this->assertEquals(1, Store::where('owner_id', $reuseRes->json('data.owner_id'))->count());

        $vendorLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07509991122',
            'password' => 'vendorpass',
            'role_filter' => 'vendor',
        ])->assertOk();

        $this->assertEquals($storeId, $vendorLogin->json('data.user.owned_store.id'));
        $vendorToken = $vendorLogin->json('data.token');

        $menuCatId = $this->asBearer($vendorToken)
            ->postJson('/api/v1/vendor/categories', ['name_ku' => 'سەرەکی'])
            ->assertCreated()
            ->json('data.id');

        $productId = $this->asBearer($vendorToken)->postJson('/api/v1/vendor/products', [
            'store_category_id' => $menuCatId,
            'name_ku' => 'بەرهەمی بینین',
            'price' => 5000,
            'cost_price' => 3000,
            'is_available' => true,
        ])->assertCreated()->json('data.id');

        $adminProducts = $this->asBearer($adminToken)
            ->getJson("/api/v1/admin/products?store_id={$storeId}")
            ->assertOk()
            ->json('data');
        $this->assertTrue(collect($adminProducts)->contains(fn ($p) => (int) $p['id'] === (int) $productId));

        $customerStore = $this->getJson("/api/v1/public/stores/{$storeId}")
            ->assertOk()
            ->json('data');
        $this->assertTrue(
            collect($customerStore['products'] ?? [])->contains(fn ($p) => (int) $p['id'] === (int) $productId)
        );
    }

    public function test_driver_status_idempotency_key_replays_same_response(): void
    {
        $driverLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07501234567',
            'password' => 'password123',
        ])->assertOk();
        $driverToken = $driverLogin->json('data.token');
        $this->assertNotEmpty($driverToken);

        $key = 'test-idem-status-'.uniqid('', true);

        $first = $this->asBearer($driverToken)
            ->withHeader('Idempotency-Key', $key)
            ->patchJson('/api/v1/driver/status', ['is_online' => true])
            ->assertOk();

        $second = $this->asBearer($driverToken)
            ->withHeader('Idempotency-Key', $key)
            ->patchJson('/api/v1/driver/status', ['is_online' => false])
            ->assertOk();

        $this->assertSame($first->json(), $second->json());
        $this->assertTrue((bool) $second->json('data.is_online'));
    }

    public function test_waiting_bonus_requires_server_timestamps_and_single_claim(): void
    {
        $driverLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07501234567',
            'password' => 'password123',
        ])->assertOk();
        $driverToken = $driverLogin->json('data.token');
        $driverUserId = $driverLogin->json('data.user.id');

        $store = Store::where('slug', 'mam-rashid')->with('products')->firstOrFail();
        $product = $store->products->firstOrFail();

        $custToken = $this->postJson('/api/v1/auth/login', [
            'phone' => '07703331122',
            'password' => 'password123',
        ])->assertOk()->json('data.token');

        $orderId = $this->asBearer($custToken)->postJson('/api/v1/customer/orders', [
            'store_id' => $store->id,
            'delivery_address' => 'تست پاداشت',
            'items' => [['product_id' => $product->id, 'quantity' => 1]],
        ])->assertCreated()->json('data.id');

        Order::where('id', $orderId)->update([
            'driver_id' => $driverUserId,
            'driver_status' => 'arrived_pickup',
            'arrived_pickup_at' => null,
            'waiting_bonus' => 0,
        ]);

        // Client minutes ignored when no server arrived_pickup_at
        $this->asBearer($driverToken)
            ->postJson("/api/v1/driver/orders/{$orderId}/waiting-bonus", ['waited_minutes' => 99])
            ->assertStatus(422);

        Order::where('id', $orderId)->update([
            'arrived_pickup_at' => now()->subMinutes(20),
        ]);

        $this->asBearer($driverToken)
            ->postJson("/api/v1/driver/orders/{$orderId}/waiting-bonus", ['waited_minutes' => 1])
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->asBearer($driverToken)
            ->postJson("/api/v1/driver/orders/{$orderId}/waiting-bonus", ['waited_minutes' => 99])
            ->assertStatus(422);

        $this->assertGreaterThan(0, (int) Order::findOrFail($orderId)->waiting_bonus);
    }

    public function test_going_online_without_gps_does_not_invent_default_coords(): void
    {
        $driverLogin = $this->postJson('/api/v1/auth/login', [
            'phone' => '07501234567',
            'password' => 'password123',
        ])->assertOk();
        $driverToken = $driverLogin->json('data.token');
        $driverUserId = $driverLogin->json('data.user.id');

        DriverProfile::where('user_id', $driverUserId)->update([
            'current_lat' => null,
            'current_lng' => null,
            'last_ping_at' => null,
            'is_online' => false,
        ]);

        $res = $this->asBearer($driverToken)
            ->patchJson('/api/v1/driver/status', ['is_online' => true])
            ->assertOk();

        $this->assertTrue((bool) $res->json('data.is_online'));
        $this->assertNull($res->json('data.current_lat'));
        $this->assertNull($res->json('data.current_lng'));
        $this->assertFalse((bool) $res->json('location_trusted'));

        $profile = DriverProfile::where('user_id', $driverUserId)->firstOrFail();
        $this->assertNull($profile->current_lat);
        $this->assertNull($profile->current_lng);
        $this->assertNotEquals(34.6295, (float) ($profile->current_lat ?? 0));
    }

    public function test_dispatch_fails_closed_when_no_eligible_online_driver(): void
    {
        DriverProfile::query()->update([
            'is_online' => false,
            'last_ping_at' => null,
        ]);

        $vendorToken = $this->postJson('/api/v1/auth/login', [
            'phone' => '07701112233',
            'password' => 'password123',
        ])->assertOk()->json('data.token');

        $custToken = $this->postJson('/api/v1/auth/login', [
            'phone' => '07703331122',
            'password' => 'password123',
        ])->assertOk()->json('data.token');

        $store = Store::where('slug', 'mam-rashid')->with('products')->firstOrFail();
        $product = $store->products->firstOrFail();

        $orderId = $this->asBearer($custToken)->postJson('/api/v1/customer/orders', [
            'store_id' => $store->id,
            'delivery_address' => 'fail-closed probe',
            'items' => [['product_id' => $product->id, 'quantity' => 1]],
        ])->assertCreated()->json('data.id');

        Order::where('id', $orderId)->update(['driver_id' => null, 'driver_status' => 'unassigned']);

        $this->asBearer($vendorToken)->postJson("/api/v1/vendor/orders/{$orderId}/accept")->assertOk();

        $ready = $this->asBearer($vendorToken)
            ->postJson("/api/v1/vendor/orders/{$orderId}/ready")
            ->assertOk();

        $this->assertNull($ready->json('data.driver_id'));
        $this->assertFalse((bool) $ready->json('dispatch.success'));

        $this->asBearer($vendorToken)
            ->postJson("/api/v1/vendor/orders/{$orderId}/dispatch-driver")
            ->assertStatus(422);
    }
}
