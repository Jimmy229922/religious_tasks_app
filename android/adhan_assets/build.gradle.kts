plugins {
    id("com.android.asset-pack")
}

assetPack {
    packName.set("adhan_assets")
    dynamicDelivery {
        deliveryType.set("install-time")
    }
}
