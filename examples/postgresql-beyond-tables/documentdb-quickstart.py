import pymongo

client = pymongo.MongoClient(
    "mongodb://lab:lab-password@127.0.0.1:10260/?tls=true&tlsAllowInvalidCertificates=true"
)
print(client.server_info()["version"])            # 7.0.0

orders = client["shop"].create_collection("orders")
orders.insert_many([
    {"customer": "ann", "items": [{"sku": "book", "qty": 2}], "total": 30, "status": "new"},
    {"customer": "bob", "items": [{"sku": "pen", "qty": 10}], "total": 12, "status": "paid"},
    {"customer": "ann", "items": [{"sku": "pen", "qty": 1}, {"sku": "book", "qty": 1}], "total": 20, "status": "paid"},
])

print(orders.count_documents({"status": "paid"}))                     # 2
print([d["customer"] for d in orders.find(
    {"items": {"$elemMatch": {"sku": "book", "qty": {"$gte": 2}}}})])  # ['ann']
orders.update_one({"customer": "bob"}, {"$set": {"status": "shipped"}, "$inc": {"total": 1}})
print(list(orders.aggregate([{"$group": {"_id": "$customer", "sum": {"$sum": "$total"}}}])))
orders.create_index([("customer", pymongo.ASCENDING)])
