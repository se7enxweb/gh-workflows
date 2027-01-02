# Counts the former contact addresses by their hashes. Prints no address.
import hashlib,re,sys
H={"9040057826a1b3efdb5f46e015fb599af9387434231e8b518a61b9e81f1217b0","ecffeb93c4f8f76f65bc5cefba992e4af53c5c0a90f9ee37e813559ce2413637","1868f8b347024ee07ac276b6218c9d009915fa84adad8763f36602347a98457d","1e68f2b8d4170758a9f9cf6df24b222a505252c862444a83fb7cb60101c5f41f","892d3198d2565bb59a1a2ba0fa95d4d6903bcb09b31bf0f9e39a43e018f17a95","858c22da0a9e42ba1916c2df0b9d9c473111b7e163afd574a9ad3b8c4598d91d","9625c67eb0d4775ef3649872f6ee4a6a5118dbb8e4d21845bee0c82164dda21c","cbe128ed2d89111d2ed2cf3e80851f5c1c0c22633daf29063ecd05ac4f61e37a"}
A=[x[0] for x in re.finditer(r"[A-Za-z0-9._+-]+@(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}",sys.stdin.read())]
print("addresses",len(A),"example",sum("@example." in a for a in A),"former ones: %d"%sum(hashlib.sha256(a.encode()).hexdigest() in H for a in A))
