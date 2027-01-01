import TipKit

print("id:", ProductTip.$viewCount.id)
print("value:", ProductTip.viewCount)
ProductTip.viewCount = 4
print("after set:", ProductTip.viewCount, ProductTip.$viewCount.wrappedValue)
print("transient-id:", ProductTip.$isFavorite.id)
var tip = ProductTip()
print("instance:", tip.localCount, tip.$localCount.id)
tip.localCount = 7
print("instance after set:", tip.localCount, tip.$localCount.wrappedValue)
