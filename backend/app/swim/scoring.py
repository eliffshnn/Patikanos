"""Yüzme uygunluk skoru (0-10): deniz suyu sıcaklığı + dalga + hava durumu."""


def water_penalty(sea_temp):
    if sea_temp is None:
        return 2  # veri yok: biraz temkinli
    if sea_temp >= 24:
        return 0
    if sea_temp >= 22:
        return 1
    if sea_temp >= 20:
        return 3
    if sea_temp >= 18:
        return 5
    if sea_temp >= 16:
        return 7
    return 9


def wave_penalty(wave):
    if wave is None:
        return 1
    if wave < 0.3:
        return 0
    if wave < 0.6:
        return 1
    if wave < 1.0:
        return 3
    if wave < 1.5:
        return 6
    return 9  # 1,5 m ve üstü: tehlikeli


def swim_score(sea_temp, wave, feels_like, wind, rain_prob, uv, dark=False):
    p = water_penalty(sea_temp) + wave_penalty(wave)
    # Sudan çıkınca üşüme
    if feels_like < 14:
        p += 3
    elif feels_like < 18:
        p += 2
    elif feels_like < 22:
        p += 1
    if wind >= 30:
        p += 3
    elif wind >= 20:
        p += 1
    if rain_prob >= 60:
        p += 2
    elif rain_prob >= 30:
        p += 1
    if uv >= 8:
        p += 1
    if dark:
        p += 5  # karanlıkta denize girilmez
    return max(0, 10 - p)


def swim_tips(sea_temp, wave, feels_like, wind, rain_prob, uv, dark=False):
    """Koşula göre kısa öneriler: [{"type": ..., "text": ...}]."""
    tips = []
    if dark:
        tips.append({"type": "safety", "text": "Karanlıkta denize girme; gün ışığını bekle"})
    if sea_temp is None:
        tips.append({"type": "water", "text": "Bu koy için su sıcaklığı verisi yok"})
    elif sea_temp < 18:
        tips.append({"type": "water", "text": f"Su çok soğuk ({sea_temp:.0f}°C): kısa gir, neopren önerilir"})
    elif sea_temp < 21:
        tips.append({"type": "water", "text": f"Su serin ({sea_temp:.0f}°C): kısa yüz, çıkınca hemen kurulan"})
    else:
        tips.append({"type": "water", "text": f"Su {sea_temp:.0f}°C, yüzmek için rahat"})
    if wave is not None and wave >= 1.0:
        tips.append({"type": "wave", "text": f"Dalga yüksek ({wave:.1f} m): denize girme"})
    elif wave is not None and wave >= 0.6:
        tips.append({"type": "wave", "text": f"Dalgalı ({wave:.1f} m): kıyıdan uzaklaşma"})
    if feels_like < 18 or wind >= 20:
        tips.append({"type": "wind", "text": "Çıkınca üşüyebilirsin: havlu ve rüzgârlık getir"})
    if rain_prob >= 30:
        tips.append({"type": "rain", "text": f"Yağmur ihtimali %{rain_prob:.0f}; gök gürültüsünde sudan çık"})
    if not dark and uv >= 6:
        tips.append({"type": "sun", "text": "UV yüksek: suya dayanıklı güneş kremi, 12–15 arası gölge"})
    if (sea_temp is not None and sea_temp < 18) or (wave is not None and wave >= 0.6):
        tips.append({"type": "safety", "text": "Yalnız yüzme; cankurtaranlı plajı tercih et"})
    return tips
