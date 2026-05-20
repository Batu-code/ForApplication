local ReplicatedStorage = game:GetService("ReplicatedStorage") -- hem server hem client erişebilir
local Players = game:GetService("Players") -- oyuncu listesi

local Ballon_Spawn_Height = 30 -- studs yükseklik
local Hit_Upward_Force = 20 -- vurma gücü
local Hit_Horizontal_Force = 25 -- yatay yön gücü(x)
local Gravity_Scale = 0.08 -- yerçekimi etkisi (düşük = daha yavaş süzülür)
local Hit_Range = 10 -- max vurma mesafesi (studs)
local Hit_Cooldown = 3 -- saniye (aynı oyuncu tekrar vurma süresi)

local remoteEvents = ReplicatedStorage:WaitForChild("RemoteEvents") -- RemoteEvents klasörünü al
local hitBalloon = remoteEvents:WaitForChild("HitBalloon") -- HitBalloon eventini al vurdu sinyali
local updateTarget = remoteEvents:WaitForChild("UpdateTarget") -- UpdateTarget eventini al hedef kime
local balloonState = remoteEvents:WaitForChild("BalloonState") -- BalloonState eventini al balon durumunu güncelle
local roundState = remoteEvents:WaitForChild("RoundState") -- RoundState eventini al round durumunu güncelle

local balloon -- balonu tüm fonksiyonlar görebilsin diye dısarıda tanımladık
local currentTarget = nil -- şu anki hedef oyuncu
local roundActive = false -- round aktif mi?
local lastHitTime = {} -- oyuncu -> son vuruş zamanı

local function pickNewTarget(excludePlayer)
	local playerList = Players:GetPlayers() -- listedeki oyuncuları al

	-- eğer sadece 1 oyuncu varsa direkt onu seç
	if #playerList == 1 then
		currentTarget = playerList[1]
		updateTarget:FireAllClients(currentTarget) -- tüm clientlara hedefi güncelle
		return
	end

	-- excludePlayer haric rastgele birini seö
	local eligible = {}
	for _, p in ipairs(playerList) do
		if p ~= excludePlayer then
			table.insert(eligible, p)
		end
	end

	currentTarget = eligible[math.random(1, #eligible)] -- eligible listeden rastgele seç
	updateTarget:FireAllClients(currentTarget) -- tüm clientlara hedefi güncelle
end

local function spawnBalloon()
	if balloon then
		balloon:Destroy() -- eski balon varsa sil
	end

	local part = Instance.new("Part") -- yeni part oluştur
	part.Name = "Balloon" -- ad koyma
	part.Shape = Enum.PartType.Ball -- küre yap
	part.Size = Vector3.new(4, 4, 4) -- boyut
	part.BrickColor = BrickColor.new("White") -- renk
	part.Material = Enum.Material.SmoothPlastic -- renk 2
	part.Position = Vector3.new(0, Ballon_Spawn_Height, 0) -- Harita ortasına, yukarı
	part.Parent = workspace -- dünyaya ekle

	local bodyForce = Instance.new("BodyForce") -- yerçekimi azalt
	bodyForce.Force = Vector3.new(0, workspace.Gravity * part:GetMass() * (1 - Gravity_Scale), 0) -- yerçekimi etkisini azalt
	bodyForce.Parent = part

	-- hava direnci simülasyonu (BodyDamper artık Roblox'ta yok)
	-- her 0.05 saniyede yatay hızı %3 azaltıyoruz → hızlı başlayıp yavaşlıyor
	task.spawn(function()
		while part.Parent do
			local vel = part.AssemblyLinearVelocity
			part.AssemblyLinearVelocity = Vector3.new(
				vel.X * 0.97, -- yatay X hızı %3 azal
				vel.Y, -- dikey Y'ye dokunma, BodyForce halleder
				vel.Z * 0.97 -- yatay Z hızı %3 azal
			)
			task.wait(0.05) -- saniyede 20 kez çalışır
		end
	end)

	part.AssemblyLinearVelocity = Vector3.new(0, 40, 0) -- spawn olunca yukarı fırlat

	balloon = part -- global değişlen kaydet

	part.Touched:Connect(function(hit)
		if not roundActive then
			return
		end

		local hitPlayer = Players:GetPlayerFromCharacter(hit.Parent)
		if hitPlayer then
			return
		end

		if hit.Position.Y < 2 then
			roundActive = false

			-- balonu ıskalayan hedef öldür
			if currentTarget and currentTarget.Character then
				local humanoid = currentTarget.Character:FindFirstChild("Humanoid")
				if humanoid then
					humanoid.Health = 0
				end
			end

			roundState:FireAllClients("ended", currentTarget)

			-- balon patlama efekti
			local popPosition = balloon.Position -- patlamadan önce konumu kaydet
			balloon:Destroy() -- balonu anında sil
			balloon = nil

			local popPart = Instance.new("Part") -- parçacık için geçici obje
			popPart.Size = Vector3.new(1, 1, 1)
			popPart.Position = popPosition -- balonun patladığı yerde
			popPart.Anchored = true -- yerinde dursun
			popPart.CanCollide = false -- çarpışmasın
			popPart.Transparency = 1 -- görünmez yap
			popPart.Parent = workspace

			local emitter = Instance.new("ParticleEmitter") -- parçacık yayıcı
			emitter.Color = ColorSequence.new({ -- renk geçişi
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 50, 50)), -- başlangıç: kırmızı
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 200, 200)), -- bitiş: açık pembe
			})
			emitter.Size = NumberSequence.new(0.4) -- parçacık boyutu
			emitter.Speed = NumberRange.new(15, 25) -- fırlatma hızı (min, max)
			emitter.Lifetime = NumberRange.new(0.5, 1.2) -- kaç saniye yaşasın
			emitter.Rate = 0 -- otomatik yayma yok, manuel tetikleyeceğiz
			emitter.Parent = popPart
			emitter:Emit(40) -- anında 40 parçacık fırlat

			game:GetService("Debris"):AddItem(popPart, 2) -- 2 sn sonra geçici objeyi sil

			task.wait(3)
			spawnBalloon()
			pickNewTarget(nil)
			roundActive = true
		end
	end)
end

spawnBalloon() -- ilk balonu oluştur

hitBalloon.OnServerEvent:Connect(function(player, lookVector)
	if player ~= currentTarget then
		return
	end -- hedef değilsen vuramazsın

	if not balloon then
		return
	end -- balon yoksa dokunma yapma

	-- balonun oyuncuya yakın olup olmadığını kontrol et
	local character = player.Character
	if not character then
		return
	end

	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart then
		return
	end

	local distance = (balloon.Position - rootPart.Position).Magnitude
	if distance > Hit_Range then
		return
	end

	local now = tick()
	if lastHitTime[player] and (now - lastHitTime[player]) < Hit_Cooldown then
		return
	end
	lastHitTime[player] = now

	-- balona hız verme
	local horizontalDir = Vector3.new(lookVector.X, 0, lookVector.Z).Unit -- yatay yön
	local velocity = (horizontalDir * Hit_Horizontal_Force) + Vector3.new(0, Hit_Upward_Force, 0) -- velocityy
	balloon.AssemblyLinearVelocity = velocity -- balona hız ver (acıkcası bilmiyorum)
	pickNewTarget(player) -- vuran oyuncu hariç yeni hedef seç
end)

Players.PlayerRemoving:Connect(function(player)
	lastHitTime[player] = nil
end)

Players.PlayerAdded:Connect(function(newPlayer)
	task.wait(2) -- oyuncunun ve client scriptinin yüklenmesini bekle
	roundActive = true -- roundu başlat
	pickNewTarget(nil) -- şimdi hedef seç ve bildir
end)
