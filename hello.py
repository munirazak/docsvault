print("hello")

if 5 > 2:
    print("Five is greater than two")

x=5
y="John"
print(x)
print(y)

x=str(3)
y=int(3)
z=float(3)
print(x, y, z)

x=5
y="john"
print(type(x))
print(type(y))

a=4
A="Sally"
print(a)
print(A)

x, y, z = "Orange", "Banana", "Cherry"
print(x, y, z)

x = y = z = "Orange"
print(x, y, z)

fruits = ["apple", "banana", "cherry"]
x, y, z = fruits
print(x, y, z)

x="python"
y="is"
z="awesome"
print(x+" "+y+" "+ z)

x="awesome"
def myfunc():
    print("Python is "+x+" in myfunc")

myfunc()

x="awesome"
def myfunc():
    x="interesting"
    print("python is "+x)

myfunc()
print("i feel python is "+x)

def myfunc():
    global x
    x = "fantastic"

myfunc()
print("python is "+x)

x="awesome"
def myfunc():
    global x
    x="fantastic"

myfunc()
print("python is "+x)