package main

import (
	"errors"
	"fmt"
	"math/bits"
	"math/rand"
	"time"
)

var Base62Chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
var charIndex [256]int

const FixedLength = 10
const pow62_9 uint64 = 13537086546263552
const M uint64 = 61 * pow62_9 // MaxBase62Capacity

// 仿射参数 a,b；要求 gcd(a,M) = 1
const a uint64 = 5701
const b uint64 = 0x9e3779b9

var aInv uint64
var bMod uint64

func init() {
	for i := range charIndex {
		charIndex[i] = -1
	}
	for idx, c := range Base62Chars {
		charIndex[c] = idx
	}

	bMod = b % M

	// 迭代扩展欧几里得
	oldR, r := int64(a), int64(M)
	oldS, s := int64(1), int64(0)
	for r != 0 {
		q := oldR / r
		oldR, r = r, oldR-q*r
		oldS, s = s, oldS-q*s
	}
	if oldR != 1 {
		panic("bad param: gcd(a, M) != 1, affine transform not invertible")
	}
	aInv = uint64((oldS%int64(M) + int64(M)) % int64(M))
}

// mulMod 高速模乘
// 前提：mod < 2^64，x, y < mod；此时 hi < mod，bits.Div64 安全
func mulMod(x, y, mod uint64) uint64 {
	x %= mod
	y %= mod
	hi, lo := bits.Mul64(x, y)
	_, rem := bits.Div64(hi, lo, mod)
	return rem
}

// permute 正向仿射混淆: y = (a*x + b) mod M
func permute(x uint64) (uint64, error) {
	if x >= M {
		return 0, errors.New("x out of range")
	}
	ax := mulMod(a, x, M)
	return (ax + bMod) % M, nil
}

// inversePermute 逆变换: x = aInv * (y - b) mod M
func inversePermute(y uint64) (uint64, error) {
	yb := (y + M - bMod) % M
	return mulMod(aInv, yb, M), nil
}

// EncodeNumber 原始数字 → 10 位 base62，首位非 0
func EncodeNumber(num uint64) (string, error) {
	if num >= M {
		return "", errors.New("num exceed max capacity")
	}
	scrambled, err := permute(num)
	if err != nil {
		return "", err
	}

	buf := make([]byte, FixedLength)
	firstIdx := scrambled / pow62_9
	rem := scrambled % pow62_9

	buf[0] = Base62Chars[firstIdx+1]
	base := uint64(len(Base62Chars))
	for i := 9; i >= 1; i-- {
		buf[i] = Base62Chars[rem%base]
		rem /= base
	}
	return string(buf), nil
}

// DecodeString 10 位 base62 → 原始数字
func DecodeString(s string) (uint64, error) {
	if len(s) != FixedLength {
		return 0, errors.New("invalid length")
	}
	if s[0] == '0' {
		return 0, errors.New("first char cannot be '0'")
	}
	fIdx := charIndex[s[0]]
	if fIdx < 0 {
		return 0, errors.New("invalid base62 char")
	}
	firstIdx := fIdx - 1
	if firstIdx < 0 || firstIdx >= 61 {
		return 0, errors.New("first char out of allowed range")
	}

	val := firstIdx * pow62_9
	base := uint64(len(Base62Chars))
	for i := 1; i < FixedLength; i++ {
		c := s[i]
		ci := charIndex[c]
		if ci < 0 {
			return 0, errors.New("invalid base62 char")
		}
		val = (mulMod(val, base, M) + uint64(ci)) % M
	}

	orig, err := inversePermute(val)
	if err != nil {
		return 0, err
	}
	return orig, nil
}

func main() {
	// 基础边界测试
	baseCases := []uint64{0, 1, 2, 100, 999999, M - 1}
	for _, n := range baseCases {
		code, err := EncodeNumber(n)
		if err != nil {
			fmt.Println("encode err:", n, err)
			continue
		}
		back, err := DecodeString(code)
		if err != nil {
			fmt.Println("decode err:", code, err)
			continue
		}
		fmt.Printf("num:%d → code:%s → back:%d, match:%v\n", n, code, back, n == back)
	}

	// 随机压力测试
	rng := rand.New(rand.NewSource(time.Now().UnixNano()))
	const N = 10000
	fail := 0
	for i := 0; i < N; i++ {
		n := rng.Uint64() % M
		code, err := EncodeNumber(n)
		if err != nil {
			fail++
			continue
		}
		back, err := DecodeString(code)
		if err != nil || back != n {
			fail++
			fmt.Printf("FAIL: %d -> %s -> %d\n", n, code, back)
		}
	}
	fmt.Printf("\nrandom test: %d cases, fail = %d\n", N, fail)
}
