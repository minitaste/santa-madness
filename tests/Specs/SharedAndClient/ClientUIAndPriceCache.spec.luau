--!strict
--[[
	ClientUIAndPriceCache.spec.luau
	Tests testable client modules in `src/client/{Util,UI}`:
	- `PriceCache`: static fallback prices, live regional MarketplaceService overrides,
	  AssetId == 0 skip, GetProductInfo error resilience, and coalesced listener notifications.
	- `UIComponents` & `UITheme`: tactile button creation, style switching, keycap badges,
	  and modal open/close state transitions.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MonetizationConfig = require(Shared:WaitForChild("Config"):WaitForChild("MonetizationConfig"))

local ClientTestable = ReplicatedStorage:WaitForChild("ClientTestable")
local PriceCache = require(ClientTestable:WaitForChild("Util"):WaitForChild("PriceCache"))
local UITheme = require(ClientTestable:WaitForChild("UI"):WaitForChild("UITheme"))
local UIComponents = require(ClientTestable:WaitForChild("UI"):WaitForChild("UIComponents"))

local TestsRoot = TestService:WaitForChild("SantaMadnessTests")
local SpecRunner = require(TestsRoot:WaitForChild("Framework"):WaitForChild("SpecRunner"))
local TestAdapter = require(TestsRoot:WaitForChild("Helpers"):WaitForChild("TestAdapter"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local beforeEach = ctx.beforeEach
	local expect = ctx.expect

	beforeEach(function()
		PriceCache._ResetForTests()
		local mp = TestAdapter.GetMarketplaceMock()
		if mp then
			mp:_Reset()
		end
	end)

	describe("PriceCache Regional Pricing & Fallbacks", function()
		it("returns static MonetizationConfig Robux prices or explicit fallback before fetch", function()
			expect(PriceCache.GetGamePassPrice("VIPNorthPolePass", 999)).toBe(
				MonetizationConfig.GamePasses.VIPNorthPolePass.PriceRobux
			)
			expect(PriceCache.GetDevProductPrice("CandyPack_Small", 999)).toBe(
				MonetizationConfig.DevProducts.CandyPack_Small.PriceRobux
			)
			expect(PriceCache.GetGamePassPrice("UnknownPassKey", 123)).toBe(123)
			expect(PriceCache.GetGamePassPrice(nil, 77)).toBe(77)
			expect(PriceCache.GetDevProductPrice(nil, nil)).toBe(0)
		end)

		it("overrides static prices with regional MarketplaceService prices and coalesces listener updates", function()
			local mp = TestAdapter.GetMarketplaceMock()
			if not mp then
				return
			end

			local vipAssetId = MonetizationConfig.GamePasses.VIPNorthPolePass.AssetId
			local smallPackId = MonetizationConfig.DevProducts.CandyPack_Small.AssetId
			mp.LiveGamePassPrices[vipAssetId] = 279
			mp.LiveProductPrices[smallPackId] = 35

			local notifyCount = 0
			PriceCache.OnPricesUpdated(function()
				notifyCount += 1
			end)

			PriceCache.StartFetch()
			-- Second StartFetch call must be a no-op
			PriceCache.StartFetch()
			TestAdapter.FlushDeferred()

			expect(PriceCache.GetGamePassPrice("VIPNorthPolePass", 0)).toBe(279)
			expect(PriceCache.GetDevProductPrice("CandyPack_Small", 0)).toBe(35)
			-- AssetId == 0 items (like SantaXRaySpecs) keep static config price
			expect(PriceCache.GetGamePassPrice("SantaXRaySpecs", 0)).toBe(
				MonetizationConfig.GamePasses.SantaXRaySpecs.PriceRobux
			)
			-- Multiple synchronous fetches coalesce into a single deferred notification batch
			expect(notifyCount).toBe(1)
		end)

		it("falls back gracefully to static config prices if GetProductInfo throws", function()
			local mp = TestAdapter.GetMarketplaceMock()
			if not mp then
				return
			end
			mp.FailGetProductInfo = true

			PriceCache.StartFetch()
			TestAdapter.FlushDeferred()

			expect(PriceCache.GetGamePassPrice("VIPNorthPolePass", 0)).toBe(
				MonetizationConfig.GamePasses.VIPNorthPolePass.PriceRobux
			)
			expect(PriceCache.GetDevProductPrice("CandyPack_Mega", 0)).toBe(
				MonetizationConfig.DevProducts.CandyPack_Mega.PriceRobux
			)
		end)
	end)

	describe("UIComponents Tactile Buttons & Modals", function()
		it("builds tactile buttons with lip shadow, optional keycap hint, and live style updates", function()
			local screen = Instance.new("ScreenGui")
			local btn = UIComponents.CreateButton({
				Name = "PlayBtn",
				Text = "READY UP",
				Size = UDim2.fromOffset(180, 48),
				Style = "Green",
				KeyHint = "R",
				Parent = screen,
			})

			expect(btn.Container.Name).toBe("PlayBtn")
			expect(btn.Button.Text).toBe("READY UP")
			expect(btn.KeyCap).toBeDefined()
			expect((btn.KeyCap :: TextLabel).Text).toBe("R")
			local stylesMap: any = UITheme.ButtonStyles
			expect(btn.Button.BackgroundColor3).toBe(stylesMap.Green.Top)

			btn:SetStyle("Gold")
			expect(btn.Button.BackgroundColor3).toBe(stylesMap.Gold.Top)

			btn:SetText("LAUNCHING!")
			expect(btn.Button.Text).toBe("LAUNCHING!")
			screen:Destroy()
		end)

		it("builds modals that open, switch header styles, and close cleanly", function()
			local screen = Instance.new("ScreenGui")
			local modal = UIComponents.CreateModal({
				Name = "ShopModal",
				Title = "NORTH POLE SHOP",
				Size = UDim2.fromOffset(600, 420),
				HeaderStyle = "Gold",
				Parent = screen,
			})

			expect(modal:IsOpen()).toBe(false)
			expect(modal.Backdrop.Visible).toBe(false)
			expect(modal.CloseButton).toBeDefined()

			modal:Open()
			expect(modal:IsOpen()).toBe(true)
			expect(modal.Backdrop.Visible).toBe(true)

			modal.HeaderTitle.Text = "CANDY VAULT"
			expect(modal.HeaderTitle.Text).toBe("CANDY VAULT")

			modal:SetHeaderStyle("Green")
			expect(modal.HeaderBanner.BackgroundColor3).toBe(UITheme.Colors.HeaderGreen)

			modal:Close()
			expect(modal:IsOpen()).toBe(false)
			TestAdapter.AdvanceTime(0.3)
			expect(modal.Backdrop.Visible).toBe(false)
			screen:Destroy()
		end)
	end)
end
