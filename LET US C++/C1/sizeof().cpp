#include <iostream>
using namespace std;
int main()
{
    int i = 10;
    cout << "size of int i = " << sizeof(i) << endl
         << "size of 'i' = " << sizeof('i') << endl
         << "size of \"i\" = " << sizeof("i");
    return 0;
}
